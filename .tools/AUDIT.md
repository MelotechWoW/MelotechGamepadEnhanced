# Gamepad Enhanced 0.1.0 audit

2026-12-31, working tree based on 3ab8ddf, Forever 1.60.1.71619, interface 16001.
ActionBar.lua SHA-256 12C23771825AAAD0F9AA0C5A619B0FDCAB6EF4562C2EF32BAC3A68F1A46401AB.
Native reference [Forever UI source](https://github.com/Gethe/wow-ui-source/tree/2b3f093/Interface/AddOns/Blizzard_GamepadActionBars).

## Follow-up audit, 2026-12-31

Version 0.1.0 on the same base and client. Candidate ActionBar.lua SHA-256 5F3C6F616E9C76952255D28F3D2C96C9E8FB51ACDA7212B3EB7EAA67D7C99109. The original baseline follows below.

- The hidden shortcut now uses a hidden parent outside lockdown, preserving Blizzard's known-form state. A simulated native show during combat left the button effectively invisible. Release restores the page only when the addon still owns the parent. Native wheel ownership takes precedence until detachment.
- Independent placement records track pressed and released positions. Disable after a press and after an open-wheel styling change restored the original anchors. A foreign replacement anchor survived cleanup.
- A single event handler applies the last settings after lockdown, including hint changes and party legend updates. No second hint listener or class visibility hook remains. Three post-hooks cover shoulder textures, native shortcut placement and party targeting.
- Shortcut changes avoided all bar texture writes. One hundred unrelated addon loads caused zero writes with a missing class button. Both relevant module load events still succeeded.
- The regular Lua suite passed all 16 saved combinations plus defaults, Paladin isolation, repeated enable and disable, simulated owner changes, denied input probes and delayed cleanup. The pull request and push job runs the same command. Remote CI is pending.

### Host comparison

Run `lua5.1 .tools/tests.lua --benchmark` for the synthetic workloads described below. Same 72-button fixture size, warmup, timing and GC procedure. Mock parent and event bookkeeping changed to support the new behavior. Timings include these costs.

| 500 pairs | Original seconds | Candidate seconds | Original KiB per pair | Candidate KiB per pair |
| --- | ---: | ---: | ---: | ---: |
| Quiet hints | 0.001 | 0.001 | Below resolution | Below resolution |
| Shortcut | 0.289 | 0.003 | 163.35 | 2.01 |
| Clean bars | 0.151 | 0.140 | 85.47 | 81.45 |

Unchanged writes remained below clock resolution. 100,000 disabled callbacks took 0.002 s, unchanged shoulder callbacks 0.028 s, settings reads 0.002 s. No addon polling, timers or binding writes. The hidden frame, cached decorations and inert secure post-hooks persist by design.

### Follow-up limitations

Verify actual protected reparenting, wheel and prompt recovery, combat use, native focus and taint in Forever. A saved option change during combat takes effect after combat. Host timings do not establish live frame cost or latency. No live profiling was enabled.

## Original baseline scope and ownership

Blizzard owns Options, controller input, form selection, targeting, and which spells are known. The addon supplies proxy settings and changes the appearance of existing controls. Hiding the Druid launcher stops its native OnUpdate combo check. The four conditional post-hooks handle atlas size resets, Druid visibility, button positioning after the wheel closes, and the party legend moving to a raid frame. No addon OnUpdate, timer, direct focus access or binding changes found. Hooks and cached frames remain allocated after disable. Simulated disabled callbacks were inert.

## Findings from additional Lua 5.1 simulations

1. ActionBar.lua, shortcutReady and watchShortcut. Hide the Druid shortcut, then simulate native UpdateVisibility showing it during combat. The addon defers hiding until PLAYER_REGEN_ENABLED. The native combo may be available in the interim. Recovery passed. Actual combat exposure is unverified. Check native behavior during a spell refresh before choosing a secure visibility mechanism. Do not force protected writes in combat.
2. ActionBar.lua, center and watchShortcut. Disable during PUSHED and the y=60 position remains until native release, which recovers. Separately, open the wheel, change Clean Action Bars, close the wheel and disable. The centered anchor remains because the refresh discarded the old snapshot while the popup owned the button. Track the shortcut independently from bar styling, preserving the native return anchor and recognizing both owned positions. Preserve foreign anchors, which passed.
3. ActionBar.lua, SetQuietHints. Simulating an in-combat toggle tripped the fixture's frame creation guard. Hint setup and alpha changes bypass the general deferral path. The fixture prohibits all creation in combat, which does not establish a Blizzard violation. Align the behavior with the documented policy or narrow that policy and test the specific controls.
4. ActionBar.lua, refresh. With a missing LeftClassAction on a simulated Druid page, 100 unrelated ADDON_LOADED events caused 200 alpha writes to one background. Current native XML normally creates that button. Filter for the relevant addon and avoid rebuilding unaffected groups.
5. The standard suite's three focus owner labels run the same loop. Input denial and negative fixtures are useful but do not model actual handoff. Add the above cases to the permanent suite when correcting them. No push or pull request CI workflow was present.

## Host measurements

Additional in-memory probes used the real Lua entry points with expanded mocks. Nine groups of eight synthetic buttons, half round, were used for the settings comparison. Each pair returned the setting to its initial value. Ten warmup pairs, ten pairs with GC paused for heap growth, then 500 pairs with GC enabled timed with os.clock. Includes mock allocations and harness overhead. No-op timings below clock resolution are unknown.

| Workload | Seconds per 500 pairs | Approximate heap growth per pair with GC paused |
| --- | ---: | ---: |
| Repeated unchanged value | Below resolution | Below resolution |
| Quiet hints on and off | 0.001 | Below resolution |
| Hide and show shortcut | 0.289 | 163 KiB |
| Clean bars off and on | 0.151 | 85 KiB |

On the smaller fixture, 100,000 disabled shoulder callbacks took 0.003 s and unchanged enabled callbacks took 0.029 s. No measurable retained heap growth for the latter after collection. No claim about client FPS or input latency. Shortcut toggling currently rebuilds the full bar twice per pair.

## Verification boundary

The standard harness passed, including saved states, restoration, input guards and negative fixtures. Missing gamepad UI and foreign anchor probes passed. All six installed hashes matched. A local test ZIP passed checksum checks and the extracted layout validated with only the TOC, two Lua files, compact icon, LICENSE and BRANDING.md. No client launch from that archive.

Player observations confirmed section navigation, compact appearance, shortcut spacing and shoulder restoration. The local taint log predates this audit and cannot clear this build. Native A and Back, popup focus, combat refreshes, party to raid changes, blocked actions, clean login comparisons, live CPU, frame times, allocations and median/p95 interaction latency remain unverified.
