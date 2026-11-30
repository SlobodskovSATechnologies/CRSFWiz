# CRSFWiz — CRSF Parameters Wizard

**Version 1.1.1** · EdgeTX · Lua · Monochrome radios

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

*These 384 × 192 LCD illustrations show screens from earlier releases with sample devices and values.*

## Features

- Discover responding CRSF devices using `DEVICE_PING` / `DEVICE_INFO`.
- Manually probe a device address in the parameter editor.
- Read fragmented parameter entries and browse a hierarchical tree (folders collapsed initially).
- Inspect supported numeric, selection, string, information and command parameters.
- Confirm writes explicitly and verify values by reading the parameter back from the device. Unsupported or invalid fields remain read-only.
- Handle command status, confirmation and cancellation where supported by the device.

## Requirements

- EdgeTX radio with Lua tools and CRSF telemetry APIs (`crossfireTelemetryPush`, `crossfireTelemetryPop`).
- Designed for a 128 × 64 monochrome LCD such as RadioMaster Boxer. Other radios and firmware versions have not been validated.
- Compatible CRSF devices that expose the parameter protocol. Device visibility depends on forwarding behavior.

> Use only on a secured, disarmed bench system. Device settings may change real hardware behavior. Never run a configuration session during operation.

## Installation

Copy the contents of the repository's `SCRIPTS` directory to the `SCRIPTS` directory at the root of the radio SD card, preserving the directory structure. Open the radio's System / Tools menu and select **CRSF Parameters Wizard**. Only the `SCRIPTS` directory is needed on the radio.

To upgrade to 1.1.1, copy both `CRSFWiz.lua` and the entire `CRSFWiz/` module directory to `/SCRIPTS/TOOLS/` on the radio.

## Controls

| Input | Action |
|---|---|
| Rotary / navigation | Select, scroll, or change a value |
| ENTER | Open, edit, or confirm |
| Long ENTER | Inspect a folder's details in the parameter tree |
| PAGE | Rescan devices, refresh parameters, or change numeric edit multiplier (context dependent) |
| RTN / EXIT | Return to the previous view or cancel |

To edit a value, select a device, open a parameter, edit it, explicitly confirm the write, then check the readback result. The tool does not guarantee delivery to or acceptance by a device.

An `!` beside a device address means the radio received conflicting identities at that address. You can inspect its parameters, but writes and commands are disabled. After resolving the address conflict, press PAGE in the device list to start a fresh discovery.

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
tests/smoke.lua            # Host-side test entry point
tests/protocol.lua         # Protocol regression cases run by smoke.lua
README.md
```

## Architecture

The launcher loads `GUI.lua` once and loads `CRSF.lua` plus only the selected section when opened. Returning to the main menu removes the active section reference and requests garbage collection. The inactive section is not loaded. Modules use `loadScript(path, "tx")` to load source and avoid creating module `.luac` caches. EdgeTX may still manage the main tool's own cache. No extra Lua libraries are required on the radio. Actual RAM savings and load time on Boxer have not been measured.

## Release notes

### 1.1.1

- Readback checks the responding device, the destination address and the decoded parameter before reporting success. The editor keeps addresses with conflicting identities read-only, including conflicts discovered during an edit.
- Commands require a complete status, timeout and information string. Lost replies to START, CONFIRM or CANCEL trigger a status poll. Device-initiated updates can complete a command between polls or dismiss a pending confirmation.
- Opening a device with zero parameters immediately displays the empty tree. A numbered `OUT_OF_RANGE` response ends the scan. Devices that omit the root entry can still expose numbered parameters.
- String writes support up to 56 bytes of text, subject to the device's own limit.
- Discovery waits for replies after the last ping, including when the transmit queue delays it. Topology marks scans that end with unsent probes as partial.

### 1.1.0

- Added main menu with Parameters and Topology.
- Split the application into five Lua files with on-demand section loading.
- Shared transport and LCD helpers; section-local state.
- Retained the V1.0.0 parameter workflow and added a truncated-FLOAT guard.
- Updated version labels and corrected the English menu label to `Parameters`.

## Validation

The test suite runs the Lua tool with mock radio APIs, synthetic CRSF frames and an LCD draw-call recorder. From the repository root, run

```sh
lua tests/smoke.lua .
```

The same command works with `texlua` in place of `lua`. The 1.1.1 suite passed on desktop Lua 5.2 and 5.4. It covers module loading, navigation, discovery, parameter editing and readback, command retries and device-initiated replies, conflicting addresses, string limits and delayed probes. Hardware validation of timing, memory use and device interoperability is still pending.

## References

- [TBS CRSF specification](https://github.com/tbs-fpv/tbs-crsf-spec/blob/main/crsf.md)
- [EdgeTX Lua reference](https://luadoc.edgetx.org/)
- [Dynamic module loading](https://luadoc.edgetx.org/latest/programming/core-concepts/loading-code-modules-dynamically/)

## License

[MIT License](LICENSE)
