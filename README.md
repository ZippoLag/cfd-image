# CFD Stack — macOS Launcher for EOF-Library

A ready-to-run environment for electromagnetic-fluid dynamics simulations on macOS, built around the [EOF-Library](https://github.com/jvencels/EOF-Library) by Juris Vencels. Includes a full GUI desktop accessible from your browser — no X11 or XQuartz needed.

---

## What this is (and how it relates to EOF-Library)

**EOF-Library** is an open-source coupler that runs [OpenFOAM](https://openfoam.org/) (fluid dynamics) and [Elmer FEM](https://www.csc.fi/web/elmer) (electromagnetics) simultaneously and in sync over MPI. The two solvers exchange field data at every time step, enabling physics that neither can handle alone — for example, a liquid metal droplet levitated by an alternating magnetic field (the built-in `levitation2D` demo).

The EOF-Library repository already offers a Docker image (`eoflibrary/eof_elmer84_of6`) and instructions for running it. **This project extends that foundation** in several important ways for macOS users:

| | EOF-Library's Docker image | This project |
|---|---|---|
| **Base** | Pre-built image from Docker Hub | Built locally from source |
| **GUI access** | X11 forwarding (broken on Apple Silicon) | Browser-based desktop via noVNC — works everywhere |
| **Geometry/meshing** | Not included | Salome (Shaper + Mesh modules) included |
| **Mesh export** | Manual | `salomeToElmer` and `salomeToOpenFOAM` plugins pre-installed |
| **Workflow** | Manual commands in a shell | Step-by-step scripts (step0 → step4) |
| **Apple Silicon** | Requires Rosetta workarounds | Handled automatically (`--platform linux/amd64`) |
| **OpenMPI** | Bundled (can conflict) | System OpenMPI shared by both OF and Elmer (required for coupling to work) |

The solver code, test cases, and coupling library are taken **directly from EOF-Library's source** — this project compiles them from scratch to ensure OpenFOAM and Elmer share the exact same MPI library, which is a hard requirement for the coupling to function.

---

## Software stack inside the image

| Component | Version | Role |
|---|---|---|
| Ubuntu | 18.04 (Bionic) | Base OS — required by OpenFOAM 6's apt package |
| OpenFOAM | 6 | CFD solver (fluid flow, free surface) |
| Elmer FEM | 8.4 | FEM solver (electromagnetics, magnetic forces) |
| EOF-Library | latest `master` | MPI coupler between the two solvers |
| Salome | 9.x (you provide) | Geometry modelling (Shaper) + meshing |
| salomeToElmer | latest | Exports Salome meshes to Elmer format |
| salomeToOpenFOAM | latest | Exports Salome meshes to OpenFOAM format |
| ParaView | system apt | Post-processing and visualisation |
| Xfce4 | 4.12 | Lightweight desktop environment |
| TigerVNC | 1.7 | VNC server (port 5901) |
| noVNC + websockify | apt | Browser-based VNC client (port 6080) |
| XRDP | apt | RDP server for Microsoft Remote Desktop (port 3390) |

---

## Prerequisites

**On your Mac:**
- [Docker Desktop](https://www.docker.com/products/docker-desktop/) installed and running
- At least **100 GB** of virtual disk space allocated to Docker (Settings → Resources → Virtual disk limit)
- A Salome 9.x tarball downloaded manually from [salome-platform.org](https://www.salome-platform.org/downloads/current-version) (their server blocks automated downloads), renamed to `salome.tar.gz` and placed in this folder

**Your folder should look like:**
```
cfd-image/
├── Dockerfile
├── salome.tar.gz       ← you provide this
├── step0-build.sh
├── step1-salome.sh
├── step2-setup.sh
├── step3-run.sh
├── step4-paraview.sh
├── README.md
└── runs/               ← created automatically, holds your case files
    └── myCase/
```

Make all scripts executable once after downloading:
```bash
chmod +x step*.sh
```

---

## Workflow

### Step 0 — Build the image *(once, ~30–60 min)*

```bash
./step0-build.sh
```

Builds the Docker image from scratch: installs OpenFOAM 6, compiles Elmer 8.4 and EOF-Library from source, extracts Salome, installs the desktop + VNC stack. Docker caches every layer, so subsequent rebuilds after small changes are fast.

---

### Step 1 — Model geometry and generate mesh *(interactive)*

```bash
./step1-salome.sh myCase
```

Starts the container with a full Linux desktop. Three ways to connect once the banner appears:

**① Browser — easiest, nothing to install:**
```
http://localhost:6080/vnc.html  →  click Connect
```

**② VNC — macOS Finder → Go → Connect to Server (⌘K):**
```
vnc://localhost:5901   (no password)
```

**③ RDP — Microsoft Remote Desktop app → Add PC:**
```
Host: localhost:3390    Username: openfoam    Password: openfoam
```

**Inside the desktop:**

Applications appear in the taskbar menu under **Science/Engineering** and as icons on the Desktop:
- **Salome** — geometry + meshing
- **OpenFOAM Terminal** — shell with OpenFOAM environment loaded
- **ElmerGUI** — Elmer FEM graphical interface
- **EOF-Library Terminal** — shell in your runs folder with full environment
- **ParaView** — visualisation

**To model and mesh your geometry in Salome:**
1. Open Salome from the Desktop or menu
2. Switch to the **Shaper** module → draw your 2D or 3D geometry, define groups for boundary conditions (these become boundary names in your solver)
3. Switch to the **Mesh** module → assign an algorithm (Netgen 2D for surface, Netgen 3D for volume), generate the mesh
4. Export:
   - **Tools → salomeToElmer** → writes `meshElmer/` into your case folder (used by Elmer)
   - **Tools → salomeToOpenFOAM** → writes `constant/polyMesh/` into your case folder (used by OpenFOAM)

Your case folder on your Mac at `runs/myCase/` is live-mounted into the container, so exported files appear there immediately.

> **Tip — adjust desktop resolution:** Open a terminal in the desktop and run `xrandr --fb 1440x900` (or any size). Takes effect instantly. To change the default, edit `VNC_GEOMETRY` in `step1-salome.sh`.

> **Tip — skip Salome:** If you don't have your own geometry yet, just press Ctrl-C to stop the container. Step 2 will automatically copy the built-in `levitation2D` demo (a liquid metal droplet levitated by an AC magnetic coil).

Press **Ctrl-C** in the terminal when you are done with Salome.

---

### Step 2 — Prepare the case *(non-interactive, runs to completion)*

```bash
./step2-setup.sh myCase 2      # second argument = number of CPU cores
```

Runs three preparation commands inside the container (no desktop started):

- **`setFields`** — initialises the volume fraction field (marks which cells start as liquid metal)
- **`decomposePar`** — splits the mesh across N cores for parallel OpenFOAM
- **`ElmerGrid`** — partitions the Elmer mesh across N cores for parallel Elmer

If your case folder has no `system/` directory yet, the `levitation2D` demo is copied in automatically.

**If using your own geometry**, edit these two files in `runs/myCase/` before running step 2:
- `system/decomposeParDict` — set `numberOfSubdomains` to match your core count
- `case.sif` — update boundary condition names to match the groups you defined in Salome

---

### Step 3 — Run the simulation *(non-interactive, live output)*

```bash
./step3-run.sh myCase 2
```

Runs the coupled solver: OpenFOAM (`mhdInterFoam6`) and Elmer (`ElmerSolver_mpi`) launch simultaneously over MPI, exchanging electromagnetic forces and fluid velocity fields at every time step. This is the core of what EOF-Library does.

Live solver output is printed to your terminal. Results accumulate in `runs/myCase/processor*/` on your Mac in real time. Press **Ctrl-C** to stop early.

---

### Step 4 — Visualise results *(interactive)*

```bash
./step4-paraview.sh myCase
```

Reconstructs the parallel results into time-step folders (`reconstructPar`), creates a `myCase.foam` entry-point file, and opens ParaView in the desktop. Connect the same way as step 1.

In ParaView: **File → Open → myCase.foam → Apply**, then use the pipeline to explore fields (velocity, pressure, electric current, magnetic force, etc.) over time.

---

## Tips and reference

**Changing resolution at runtime** (inside the desktop terminal):
```bash
xrandr --fb 1440x900    # adjust to your screen
```

**Fullscreen the browser:** Press **F11** (Fn+F11 on Mac keyboards), or Safari → View → Enter Full Screen. Click the arrow tab on the left edge of the noVNC toolbar to hide it.

**Opening a raw shell** (equivalent to the original `start-cfd.sh`):
```bash
docker run --rm -it --platform linux/amd64 \
  -v "${PWD}/runs:/home/openfoam/EOF-Library/runs" \
  cfd-stack:latest bash -l
```

**Rebuilding after Dockerfile changes:**
```bash
./step0-build.sh
```
Docker caches unchanged layers, so only the modified layers rebuild.

**Updating EOF-Library inside a running container:**
```bash
eofUpdate
```

**Number of cores:** The second argument to step2 and step3 must match. On a Mac, using the number of performance cores (not efficiency cores) gives the best results — check Activity Monitor → CPU to see your core count.

**Case files are yours:** Everything in `runs/myCase/` lives on your Mac and persists between container runs. The container itself is stateless and disposable.

---

## Citing

If you publish work that uses these simulations, please cite EOF-Library:

> Juris Vencels, Peter Råback, Vadims Geža, *EOF-Library: Open-source Elmer FEM and OpenFOAM coupler for electromagnetics and fluid dynamics*, SoftwareX, Volume 9, 2019, Pages 68–72. https://doi.org/10.1016/j.softx.2019.01.007

---

## Licences

- EOF-Library: GPL v3
- OpenFOAM: GPL v3
- Elmer FEM: LGPL v2.1
- Salome: LGPL v2.1
- ParaView: BSD
- This launcher (Dockerfile + scripts): MIT — do whatever you like with it