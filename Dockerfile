# syntax=docker/dockerfile:1
# ──────────────────────────────────────────────────────────────────────────────
# EOF-Library image: OpenFOAM 6 + Elmer FEM (MPI) + EOF-Library + Salome + ParaView
#
# Remote desktop options (all start automatically via step1-salome.sh):
#   noVNC  → browser (no install!) → http://localhost:6080/vnc.html
#   VNC    → any VNC client        → localhost:5901  (no password)
#   RDP    → Microsoft Remote Desktop → localhost:3390  user:openfoam pass:openfoam
#
# Key compatibility constraints:
#   - EOF-Library targets OpenFOAM 6 (solver name: mhdInterFoam6)
#   - openfoam6 apt package ONLY exists for Ubuntu 18.04 (bionic)
#   - Elmer and OpenFOAM MUST share the same OpenMPI build
#   - Salome must be downloaded manually:
#       1. Register at https://www.salome-platform.org/downloads/current-version
#       2. Download Universal Linux / UB18.04 tarball for any 9.x release
#       3. Rename to salome.tar.gz and place next to this Dockerfile
# ──────────────────────────────────────────────────────────────────────────────
FROM ubuntu:18.04

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=UTC

# ── Base system & build tools ─────────────────────────────────────────────────
RUN apt-get update && apt-get install -y \
    build-essential git wget curl gnupg ca-certificates lsb-release \
    software-properties-common \
    gfortran libblas-dev liblapack-dev \
    libopenmpi-dev openmpi-bin \
    python3 python3-pip \
    libgl1-mesa-glx libgl1-mesa-dri libglu1-mesa \
    libxrender1 libxcursor1 libxft2 libxinerama1 \
    libxt6 libxmu6 libxi6 libxss1 libxtst6 \
    libxkbcommon-x11-0 libdbus-1-3 \
    libboost-all-dev libeigen3-dev \
    libnetcdf-dev libhdf5-dev \
    flex bison \
    && rm -rf /var/lib/apt/lists/*

# ── Newer CMake from Kitware ──────────────────────────────────────────────────
RUN wget -qO /tmp/cmake-keyring.gpg https://apt.kitware.com/keys/kitware-archive-latest.asc \
 && gpg --dearmor < /tmp/cmake-keyring.gpg > /usr/share/keyrings/kitware-archive-keyring.gpg \
 && echo "deb [signed-by=/usr/share/keyrings/kitware-archive-keyring.gpg] https://apt.kitware.com/ubuntu/ bionic main" \
     > /etc/apt/sources.list.d/kitware.list \
 && apt-get update \
 && apt-get install -y cmake \
 && rm -rf /var/lib/apt/lists/* /tmp/cmake-keyring.gpg

# ── OpenFOAM 6 ───────────────────────────────────────────────────────────────
RUN add-apt-repository universe \
 && wget -qO /etc/apt/trusted.gpg.d/openfoam.asc https://dl.openfoam.org/gpg.key \
 && echo "deb http://dl.openfoam.org/ubuntu bionic main" \
     > /etc/apt/sources.list.d/openfoam.list \
 && apt-get update \
 && apt-get install -y openfoam6 \
 && rm -rf /var/lib/apt/lists/*

RUN echo "export WM_MPLIB=SYSTEMOPENMPI" >> /opt/openfoam6/etc/bashrc
RUN echo 'source /opt/openfoam6/etc/bashrc' >> /etc/bash.bashrc
ENV FOAM_BASH=/opt/openfoam6/etc/bashrc

# ── Elmer FEM 8.4 ────────────────────────────────────────────────────────────
RUN git clone --depth=1 --branch release-8.4 \
    https://github.com/ElmerCSC/elmerfem.git /opt/elmerfem-src

RUN sed -i 's/ADD_SUBDIRECTORY(tests)/# ADD_SUBDIRECTORY(tests)/gI' \
      /opt/elmerfem-src/fem/CMakeLists.txt

RUN mkdir -p /opt/elmerfem-build \
 && cd /opt/elmerfem-build \
 && cmake \
      -DWITH_MPI=TRUE \
      -DWITH_Trilinos=FALSE \
      -DWITH_OpenMP=TRUE \
      -DELMER_TESTS=OFF \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=/opt/elmer \
      /opt/elmerfem-src \
 && make -j$(nproc) \
 && make install \
 && rm -rf /opt/elmerfem-build /opt/elmerfem-src

ENV PATH="/opt/elmer/bin:${PATH}"
ENV LD_LIBRARY_PATH="/opt/elmer/lib:/usr/lib/x86_64-linux-gnu/openmpi/lib"

# ── EOF-Library ──────────────────────────────────────────────────────────────
RUN git clone --depth=1 https://github.com/jvencels/EOF-Library.git /opt/EOF-Library

RUN bash -lc "\
    source /opt/openfoam6/etc/bashrc && \
    source /opt/EOF-Library/etc/bashrc && \
    cd /opt/EOF-Library && \
    eofCompile && \
    cd solvers/mhdInterFoam6 && \
    wmake"

RUN echo 'source /opt/EOF-Library/etc/bashrc' >> /etc/bash.bashrc
RUN echo 'alias eofUpdate="cd /opt/EOF-Library && git pull && eofCompile"' \
    >> /etc/bash.bashrc

# Bake solver paths into /etc/environment so mpirun workers find mhdInterFoam6
# and so non-login shells (step2, step3) can also find all tools
RUN bash -lc "\
    source /opt/openfoam6/etc/bashrc && \
    source /opt/EOF-Library/etc/bashrc && \
    echo \"PATH=\${FOAM_USER_APPBIN}:\${FOAM_APPBIN}:\${WM_PROJECT_DIR}/bin:/opt/elmer/bin:/opt/salome:\${PATH}\" >> /etc/environment && \
    echo \"LD_LIBRARY_PATH=\${FOAM_USER_LIBBIN}:\${FOAM_LIBBIN}:\${LD_LIBRARY_PATH}\" >> /etc/environment && \
    echo \"WM_PROJECT_DIR=\${WM_PROJECT_DIR}\" >> /etc/environment && \
    echo \"FOAM_MPI=\${FOAM_MPI}\" >> /etc/environment && \
    echo \"FOAM_USER_APPBIN=\${FOAM_USER_APPBIN}\" >> /etc/environment && \
    echo \"FOAM_APPBIN=\${FOAM_APPBIN}\" >> /etc/environment && \
    echo \"FOAM_USER_LIBBIN=\${FOAM_USER_LIBBIN}\" >> /etc/environment && \
    echo \"FOAM_LIBBIN=\${FOAM_LIBBIN}\" >> /etc/environment"

# Also write a sourceable env file that step2/step3 can use explicitly
RUN bash -lc "\
    source /opt/openfoam6/etc/bashrc && \
    source /opt/EOF-Library/etc/bashrc && \
    echo 'source /opt/openfoam6/etc/bashrc' > /etc/cfd-env.sh && \
    echo 'source /opt/EOF-Library/etc/bashrc' >> /etc/cfd-env.sh && \
    echo 'export PATH=/opt/elmer/bin:/opt/salome:\$PATH' >> /etc/cfd-env.sh && \
    echo 'export LIBGL_ALWAYS_SOFTWARE=1' >> /etc/cfd-env.sh && \
    echo 'export MESA_GL_VERSION_OVERRIDE=3.3' >> /etc/cfd-env.sh" \
 && chmod +x /etc/cfd-env.sh

# ── Salome ───────────────────────────────────────────────────────────────────
COPY salome.tar.gz /tmp/salome.tar.gz
RUN mkdir -p /opt/salome \
 && tar -xzf /tmp/salome.tar.gz -C /opt/salome --strip-components=1 \
 && rm /tmp/salome.tar.gz

RUN find /opt/salome -maxdepth 2 -name "salome" -exec chmod +x {} \; \
 && find /opt/salome -name "*.py"  -exec chmod +x {} \; \
 && find /opt/salome -name "*.sh"  -exec chmod +x {} \; \
 && chmod -R a+rX /opt/salome

ENV PATH="/opt/salome:${PATH}"

RUN git clone --depth=1 https://github.com/jvencels/salomeToElmer.git \
      /opt/salomeToElmer \
 && git clone --depth=1 https://github.com/nicolasedh/salomeToOpenFOAM.git \
      /opt/salomeToOpenFOAM \
 && chmod -R a+rX /opt/salomeToElmer /opt/salomeToOpenFOAM

ENV SALOME_PLUGINS_PATH="/opt/salomeToElmer:/opt/salomeToOpenFOAM"

# ── ParaView ──────────────────────────────────────────────────────────────────
RUN apt-get update && apt-get install -y paraview \
    && rm -rf /var/lib/apt/lists/*

# ── Desktop environment (Xfce4) ───────────────────────────────────────────────
RUN apt-get update && apt-get install -y \
    xfce4 xfce4-terminal \
    mesa-utils x11-apps x11-utils x11-xserver-utils \
    dbus-x11 xauth \
    fonts-dejavu-core \
    --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*

# ── VNC (TigerVNC) — port 5901 ───────────────────────────────────────────────
RUN apt-get update && apt-get install -y \
    tigervnc-standalone-server tigervnc-common \
    --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*

# ── noVNC — port 6080 (browser, zero client install) ─────────────────────────
RUN apt-get update && apt-get install -y \
    novnc websockify \
    --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*

# ── XRDP (RDP) — port 3390 ───────────────────────────────────────────────────
RUN apt-get update && apt-get install -y \
    xrdp \
    --no-install-recommends \
 && rm -rf /var/lib/apt/lists/* \
 && sed -i 's/port=3389/port=3390/' /etc/xrdp/xrdp.ini \
 && sed -i 's/max_bpp=32/max_bpp=24/' /etc/xrdp/xrdp.ini \
 && adduser xrdp ssl-cert

# ── Application menu .desktop entries ────────────────────────────────────────
# These make Salome, OpenFOAM, Elmer and EOF-Library appear in Xfce menus
RUN mkdir -p /usr/share/applications

# Salome
RUN cat > /usr/share/applications/salome.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=Salome
Comment=Geometry and meshing platform
Exec=bash -lc "source /etc/cfd-env.sh && salome"
Icon=applications-engineering
Terminal=true
Categories=Science;Engineering;
EOF

# OpenFOAM terminal (sources the OF environment automatically)
RUN cat > /usr/share/applications/openfoam.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=OpenFOAM Terminal
Comment=Terminal with OpenFOAM 6 environment loaded
Exec=bash -lc "source /etc/cfd-env.sh && xfce4-terminal"
Icon=utilities-terminal
Terminal=false
Categories=Science;Engineering;
EOF

# ElmerGUI
RUN cat > /usr/share/applications/elmergui.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=ElmerGUI
Comment=Elmer FEM graphical interface
Exec=bash -lc "source /etc/cfd-env.sh && ElmerGUI"
Icon=applications-science
Terminal=false
Categories=Science;Engineering;
EOF

# EOF-Library terminal
RUN cat > /usr/share/applications/eof-library.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=EOF-Library Terminal
Comment=Terminal with OpenFOAM + Elmer + EOF-Library environment
Exec=bash -lc "source /etc/cfd-env.sh && cd ~/EOF-Library/runs && xfce4-terminal"
Icon=utilities-terminal
Terminal=false
Categories=Science;Engineering;
EOF

# ParaView (already installed, just ensure it appears in Science category)
RUN cat > /usr/share/applications/paraview-cfd.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=ParaView
Comment=Scientific data visualisation
Exec=bash -lc "source /etc/cfd-env.sh && paraview"
Icon=paraview
Terminal=false
Categories=Science;Engineering;
EOF

# Desktop shortcuts folder
RUN mkdir -p /etc/skel/Desktop \
 && cp /usr/share/applications/salome.desktop /etc/skel/Desktop/ \
 && cp /usr/share/applications/openfoam.desktop /etc/skel/Desktop/ \
 && cp /usr/share/applications/elmergui.desktop /etc/skel/Desktop/ \
 && cp /usr/share/applications/eof-library.desktop /etc/skel/Desktop/ \
 && cp /usr/share/applications/paraview-cfd.desktop /etc/skel/Desktop/ \
 && chmod +x /etc/skel/Desktop/*.desktop

# ── Runtime user ─────────────────────────────────────────────────────────────
RUN useradd -m -s /bin/bash openfoam \
 && echo "openfoam:openfoam" | chpasswd \
 && mkdir -p /home/openfoam/EOF-Library/runs \
 && chown -R openfoam:openfoam /home/openfoam

# Copy desktop shortcuts to openfoam home
RUN mkdir -p /home/openfoam/Desktop \
 && cp /etc/skel/Desktop/*.desktop /home/openfoam/Desktop/ \
 && chown -R openfoam:openfoam /home/openfoam/Desktop

# Xfce session file for both VNC and RDP
RUN echo "startxfce4" > /home/openfoam/.xsession \
 && chmod +x /home/openfoam/.xsession \
 && chown openfoam:openfoam /home/openfoam/.xsession

# VNC xstartup
RUN mkdir -p /etc/vnc && cat > /etc/vnc/xstartup << 'EOF'
#!/bin/bash
export LIBGL_ALWAYS_SOFTWARE=1
export MESA_GL_VERSION_OVERRIDE=3.3
unset SESSION_MANAGER
unset DBUS_SESSION_BUS_ADDRESS
exec startxfce4
EOF
RUN chmod +x /etc/vnc/xstartup

# XRDP session
RUN echo "LIBGL_ALWAYS_SOFTWARE=1" >> /etc/environment \
 && echo "MESA_GL_VERSION_OVERRIDE=3.3" >> /etc/environment \
 && cat > /etc/xrdp/startwm.sh << 'EOF'
#!/bin/sh
export LIBGL_ALWAYS_SOFTWARE=1
export MESA_GL_VERSION_OVERRIDE=3.3
exec startxfce4
EOF
RUN chmod +x /etc/xrdp/startwm.sh

RUN apt-get update && apt-get install -y gosu && rm -rf /var/lib/apt/lists/*

EXPOSE 5901 6080 3390

COPY <<'ENTRYPOINT_SH' /usr/local/bin/docker-entrypoint.sh
#!/bin/bash

# ── UID/GID alignment ────────────────────────────────────────────────────────
if [ -n "$HOST_USER_ID" ] && [ "$HOST_USER_ID" != "$(id -u openfoam)" ]; then
    usermod -u "$HOST_USER_ID" openfoam 2>/dev/null || true
fi
if [ -n "$HOST_USER_GID" ] && [ "$HOST_USER_GID" != "$(id -g openfoam)" ]; then
    groupmod -g "$HOST_USER_GID" openfoam 2>/dev/null || true
fi
chown -R openfoam:openfoam /home/openfoam 2>/dev/null || true

# ── Only start GUI services if GUI mode is requested ─────────────────────────
# GUI mode = default (no args or bash -l). Non-GUI = explicit command passed
# by step2/step3 scripts which use --entrypoint /bin/bash directly.
if [ "${CFD_NO_GUI:-0}" != "1" ]; then

    # ── VNC ──────────────────────────────────────────────────────────────────
    VNC_DIR=/home/openfoam/.vnc
    mkdir -p "$VNC_DIR"
    cp /etc/vnc/xstartup "$VNC_DIR/xstartup"
    chmod +x "$VNC_DIR/xstartup"
    chown -R openfoam:openfoam "$VNC_DIR"
    rm -f /tmp/.X1-lock /tmp/.X11-unix/X1 2>/dev/null || true

    gosu openfoam vncserver :1 \
        -geometry "${VNC_GEOMETRY:-1920x1080}" \
        -depth 24 \
        -localhost no \
        -SecurityTypes None \
        --I-KNOW-THIS-IS-INSECURE \
        2>&1 | sed 's/^/[VNC]  /' || echo "[VNC]  WARNING: vncserver failed"

    # ── noVNC ────────────────────────────────────────────────────────────────
    websockify --daemon --web=/usr/share/novnc 6080 localhost:5901 \
        2>&1 | sed 's/^/[noVNC] /' || echo "[noVNC] WARNING: websockify failed"

    # ── XRDP ─────────────────────────────────────────────────────────────────
    rm -f /var/run/xrdp/xrdp.pid 2>/dev/null || true
    mkdir -p /var/run/xrdp
    /usr/sbin/xrdp-sesman --daemon 2>/dev/null || true
    /usr/sbin/xrdp --nodaemon 2>/dev/null &
    sleep 1 && echo "[XRDP]  started on port 3390"

    echo ""
    echo "╔══════════════════════════════════════════════════════════════════╗"
    echo "║  Remote desktop is ready — three ways to connect:               ║"
    echo "║                                                                  ║"
    echo "║  1. BROWSER (easiest, no install):                               ║"
    echo "║     http://localhost:6080/vnc.html  → click Connect             ║"
    echo "║                                                                  ║"
    echo "║  2. VNC — Finder → Go → Connect to Server (⌘K):                 ║"
    echo "║     vnc://localhost:5901   (no password)                         ║"
    echo "║                                                                  ║"
    echo "║  3. RDP — Microsoft Remote Desktop app → Add PC:                 ║"
    echo "║     Host: localhost:3390                                          ║"
    echo "║     Username: openfoam   Password: openfoam                      ║"
    echo "║                                                                  ║"
    echo "║  In the desktop: apps are in the menu under Science/Engineering  ║"
    echo "║  and as icons on the Desktop. Open a terminal and run: salome    ║"
    echo "╚══════════════════════════════════════════════════════════════════╝"
    echo ""

fi

exec gosu openfoam "$@"
ENTRYPOINT_SH

RUN chmod +x /usr/local/bin/docker-entrypoint.sh

WORKDIR /home/openfoam/EOF-Library/runs
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["/bin/bash", "-l"]