# CRSFWiz — CRSF Parameters Wizard

**Version 1.1.0** · EdgeTX · Lua · Monochrome radios

A lightweight CRSF device configuration tool for secured bench setups.

## Screenshots

### Parameters

| Main menu | Discovered devices |
| :---: | :---: |
| ![Main menu](docs/images/home.png) | ![Discovered devices](docs/images/devices.png) |

| Parameter tree | Editing a numeric value |
| :---: | :---: |
| ![Parameter tree](docs/images/parameters.png) | ![Editing a numeric value](docs/images/edit.png) |

| Readback result |
| :---: |
| ![Readback result](docs/images/readback.png) |

### Topology

| Topology scan | Logical reachability |
| :---: | :---: |
| ![Topology scan](docs/images/topology-scan.png) | ![Logical reachability](docs/images/topology.png) |

| Device identity details |
| :---: |
| ![Device identity details](docs/images/topology-details.png) |

*LCD previews: PNG illustrations styled as a monochrome LCD (384 × 192 pixels), redrawn from the existing mocked EdgeTX screens. These are not pixel-exact simulator captures or photographs; sample device identities and values are illustrative.*

## Features

- Discover responding CRSF devices using `DEVICE_PING` / `DEVICE_INFO`.
- Manually probe a device address in the parameter editor.
- Read fragmented parameter entries and browse a hierarchical tree (folders collapsed initially).
- Inspect supported numeric, selection, string, information and command parameters.
- Confirm writes explicitly and verify values by readback; unsupported or invalid fields remain read-only.
- Handle command status, confirmation and cancellation where supported by the device.

## Requirements

- EdgeTX radio with Lua tools and CRSF telemetry APIs (`crossfireTelemetryPush`, `crossfireTelemetryPop`).
- Designed for a 128 × 64 monochrome LCD such as RadioMaster Boxer. Other radios and firmware versions have not been validated.
- Compatible CRSF devices that expose the parameter protocol. Device visibility depends on forwarding behavior.

> Use only on a secured, disarmed bench system. Device settings may change real hardware behavior. Never run a configuration session during operation.

## Installation

Copy the contents of the repository's `SCRIPTS` directory to the `SCRIPTS` directory at the root of the radio SD card, preserving the directory structure. Open the radio's System / Tools menu and select **CRSF Parameters Wizard**. Only the `SCRIPTS` directory is needed on the radio.

## Controls

| Input | Action |
|---|---|
| Rotary / navigation | Select, scroll, or change a value |
| ENTER | Open, edit, or confirm |
| Long ENTER | Inspect a folder's details in the parameter tree |
| PAGE | Rescan devices, refresh parameters, or change numeric edit multiplier (context dependent) |
| RTN / EXIT | Return to the previous view or cancel |

To edit a value, select a device, open a parameter, edit it, explicitly confirm the write, then check the readback result. The tool does not guarantee delivery to or acceptance by a device.

## Main menu

- **Parameters** — the original parameter wizard, now in its own module.
- **Topology** — read-only list/tree of devices that responded to discovery, with address and identity details. ENTER opens details; PAGE repeats discovery; RTN returns to the main menu. `!` means conflicting identity data was received for an address; `*` indicates a partial scan. Identical replies are counted, not duplicated.

### Topology limitations

The tree represents logical reachability from the radio, not physical links. Standard CRSF discovery responses do not describe neighboring devices, ports, routes or hop counts. The scan uses broadcast and selected directed probes; it is not an exhaustive address scan. Absence from the view does not prove a device is offline. Address collisions with indistinguishable replies cannot be detected. No routing configuration or custom protocol extensions are implemented.

## Repository layout

```text
SCRIPTS/TOOLS/
├── CRSFWiz.lua            # Main menu and lazy loader
└── CRSFWiz/
    ├── Parameters.lua     # Parameter wizard
    ├── Topology.lua       # Logical reachability view
    ├── CRSF.lua           # Transport constants and device parser
    └── GUI.lua            # LCD and navigation helpers
docs/images/               # LCD previews and screenshot gallery
tests/smoke.lua            # Host-side mock test
README.md
```

## Architecture

The launcher loads `GUI.lua` once and loads `CRSF.lua` plus only the selected section when opened. Returning to the main menu removes the active section reference and requests garbage collection. The inactive section is not loaded. Modules use `loadScript(path, "tx")` to load source and avoid creating module `.luac` caches. EdgeTX may still manage the main tool's own cache. No extra Lua libraries are required on the radio. Actual RAM savings and load time on Boxer have not been measured.

## Release notes

- Added main menu with Parameters and Topology.
- Split the application into five Lua files with on-demand section loading.
- Shared transport and LCD helpers; section-local state.
- Retained the V1.0.0 parameter workflow and added a truncated-FLOAT guard.
- Updated version labels and corrected the English menu label to `Parameters`.

When upgrading from V1.0.0, replace the main Lua file and install the entire `CRSFWiz/` module directory together. Do not mix module versions.

## Validation

The host-side smoke test runs the actual Lua source using mock radio APIs, synthetic device frames and an LCD draw-call recorder. Run from the repository root with Lua 5.3/5.4 or `texlua`:

```sh
texlua tests/smoke.lua .
```

Tested in a host Lua runtime: discovery, collapsed/expanded folders, numeric edit, explicit confirmation, write/readback, and navigation. V1.1.0 additionally checks lazy-load order, topology discovery/details, rescan and module exit. Physical radio compatibility, timing, memory and full protocol interoperability remain unverified.

## References

- [TBS CRSF specification](https://github.com/tbs-fpv/tbs-crsf-spec/blob/main/crsf.md)
- [EdgeTX Lua reference](https://luadoc.edgetx.org/)
- [Dynamic module loading](https://luadoc.edgetx.org/latest/programming/core-concepts/loading-code-modules-dynamically/)

No license has been selected; add the intended license before public distribution.
