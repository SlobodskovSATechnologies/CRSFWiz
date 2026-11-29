# CRSFWiz — CRSF Parameters Wizard

**Version 1.0.0** · EdgeTX · Lua · Monochrome radios

A lightweight CRSF device configuration tool for secured bench setups.

## Screenshots

V1.0.0 starts with device discovery and opens the parameter wizard directly.

| Device discovery | Discovered devices |
| :---: | :---: |
| ![Device discovery](docs/images/discovery.png) | ![Discovered devices](docs/images/devices.png) |

| Collapsed parameter tree | Expanded parameter folder |
| :---: | :---: |
| ![Collapsed parameter tree](docs/images/parameters.png) | ![Expanded parameter folder](docs/images/expanded.png) |

| Parameter details | Editing a numeric value |
| :---: | :---: |
| ![Parameter details](docs/images/details.png) | ![Editing a numeric value](docs/images/edit.png) |

| Write confirmation | Readback result |
| :---: | :---: |
| ![Write confirmation](docs/images/confirm.png) | ![Readback result](docs/images/readback.png) |

*LCD previews: 384 × 192 PNG images (3× enlargement of the 128 × 64 LCD), generated from the script’s drawing calls using mocked EdgeTX APIs and synthetic device replies. They are not photographs or native EdgeTX simulator captures. All sample device identities and values are illustrative.*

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

## Repository layout

```text
SCRIPTS/TOOLS/CRSFWiz.lua   # Standalone Lua tool
docs/images/               # LCD previews and screenshot gallery
tests/smoke.lua            # Host-side mock test
README.md
```

## Release notes

Initial single-file parameter wizard. Starts directly with device discovery. The Lua source is the original V1.0.0, unchanged. This release has no Topology menu.

## Validation

The host-side smoke test runs the actual Lua source using mock radio APIs, synthetic device frames and an LCD draw-call recorder. Run from the repository root with Lua 5.3/5.4 or `texlua`:

```sh
texlua tests/smoke.lua .
```

Tested in a host Lua runtime: discovery, collapsed/expanded folders, numeric edit, explicit confirmation, write/readback, and navigation. Physical radio compatibility, timing, memory and full protocol interoperability remain unverified.

## References

- [TBS CRSF specification](https://github.com/tbs-fpv/tbs-crsf-spec/blob/main/crsf.md)
- [EdgeTX Lua reference](https://luadoc.edgetx.org/)

No license has been selected; add the intended license before public distribution.
