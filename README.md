# pilot-light

A launchd job that stops a fast 5K display from stuttering at 120 Hz on your Mac.

## Why

On a Mac with an M5 Pro, Max or Ultra, everything stutters on a Studio Display XDR, or any other
external 5K display at 100 Hz or more.

It's a macOS bug (seen on 27.3.1; FB26177768): when the Mac isn't busy, its memory fabric runs too
slowly to get every frame out in time.

`pilot-light` keeps the chip's ProRes encoder open but practically idle, which gets macOS to speed the
fabric up while the CPU and GPU still sleep. On an M5 Pro with a Studio Display XDR at 120 Hz:

|                       | Late frames | Power (whole Mac, idle) |
| --------------------- | ----------- | ----------------------- |
| Without `pilot-light` | 27 to 48%   | 6.5 W                   |
| With `pilot-light`    | 1 to 2%     | 8.3 W                   |

The built-in display isn't affected, and M6 Macs reportedly aren't either.

## Install

[Homebrew](https://brew.sh) is recommended:

```bash
brew install --cask lightningboltemoji/tap/pilot-light
```

or manually from the [releases page](https://github.com/lightningboltemoji/pilot-light/releases).

Then start the background agent:

```bash
pilot-light install
```

There's nothing to set up. It's active while there's an external display with at least 10 million
pixels (5K, or a 5120 x 2160 ultrawide) at 100 Hz or more, and pauses:

- on battery
- while the screen is locked or asleep

## Usage

```bash
pilot-light             # what it's doing
pilot-light stop        # stop, across reboots
pilot-light start       # resume
pilot-light install     # install and start the background agent
pilot-light uninstall   # stop and remove it
pilot-light --version
```

## Files

| Path                                                   | Contents                     |
| ------------------------------------------------------ | ---------------------------- |
| `~/Library/LaunchAgents/zip.tanner.pilot-light.plist`  | LaunchAgent                  |
| `~/Library/Application Support/pilot-light/agent.json` | What the agent last reported |
| `~/Library/Logs/pilot-light.log`                       | Log                          |

## Thanks

To [M5ScrollBoost](https://github.com/fwedbo/M5ScrollBoost) and
[M5GPUBoost](https://github.com/ImpulsePie/M5GPUBoost), which found that keeping the GPU at work fixes
this. That speeds the fabric up, too, but uses ~4x the extra power (8 W vs 2 W).
