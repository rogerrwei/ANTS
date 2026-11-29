# ANTS

ANTS is a small Mac menu-bar app. It mines Monero while you choose how much of the chip it may use, and it stops on battery at a percentage you set.

The icon sits at the top of the screen. Click it. There is no window.

## The panel

- **CPU** is the share of the processor. The miner can only run on whole cores, so nearby numbers can feel the same. 30% of an 8-core Mac is 2 cores.
- **Battery** is the stop line. On battery, mining pauses at that level and stays paused until the battery is 3 points higher, so it does not flicker. Plugged in, it keeps going. A desktop ignores this.
- **Only when I'm away** waits until the keyboard and trackpad have been quiet for 2 minutes, then mines. The moment you touch the Mac, it pauses. Turn it off and ANTS mines as soon as you press the button. It is on to start.
- **Start automatically** turns ANTS on now and opens it when you log in. You can still press Stop.
- **Address** is a public Monero address, the kind that starts with 4 or 8. ANTS never asks for a seed phrase.
- **Pool** is where the work goes. It starts on `pool.supportxmr.com:443`.
- **ANTS** turns it on. **Stop** turns it off. **Quit** leaves the menu bar.

The ant outline means it is waiting or off. A filled ant means it is mining.

If the Mac reports serious heat, ANTS pauses until it cools down. While it is actually mining, the Mac will not go to sleep on its own. The display still can.

## Install the miner

ANTS does not download a miner. It runs XMRig, which you install yourself:

```bash
brew install xmrig
```

Intel Homebrew puts it in `/usr/local/bin/xmrig`. Apple Silicon Homebrew puts it in `/opt/homebrew/bin/xmrig`. Either one is fine. You can also point ANTS at a binary with the `ANTS_XMRIG` environment variable.

A laptop CPU earns a small amount of Monero. This spends power and makes heat to do it. SupportXMR charges its own pool fee. XMRig, on its default setting, also gives 1% of mining time to the XMRig developers.

## Build ANTS

You need macOS 13 or newer and the Xcode command line tools (`xcode-select --install`).

```bash
./scripts/build-app.sh
open ANTS.app
```

The first time, if macOS says it cannot verify the app, right-click `ANTS.app` and choose Open.

For **Start automatically**, move `ANTS.app` to `/Applications` first. If the panel asks, allow ANTS under System Settings → General → Login Items.

Settings are saved at `~/Library/Application Support/ANTS/settings.json`. The miner log is `miner.log` in that same folder. ANTS writes an `xmrig.json` there when it starts. That file contains your public address.

Changing the CPU percentage, the address, or the pool restarts the miner. Starting again spends a little time rebuilding its dataset.

## What the tests cover

The rules for idle, battery, heat, and the XMRig config are plain Swift, with no AppKit. On a Mac, or anywhere else with Swift:

```bash
swift test
```

## What it will not do

The icon stays in the menu bar whenever ANTS is running. It does not hide, and it does not open at login unless you turn that on. Stop turns mining off. Quit closes the app and stops XMRig. The next time you open ANTS it remembers Stop, unless Start automatically is on, in which case it turns on again. If you force-quit ANTS from Activity Monitor, quit `xmrig` there too.
