# Contributing

Run `lua5.1 .tools/tests.lua` from the repository root. Keep changes focused and cover new behavior with tests. Preserve native Options navigation and avoid idle work.

For WoW Forever, copy ActionBar.lua, MelotechGamepadEnhanced.toc, MelotechGamepadEnhanced.lua, MelotechSmall.tga, LICENSE and BRANDING.md into the MelotechGamepadEnhanced addon folder. Verify installed checksums against source. Keep tests and development files out of the installation.

Run `lua5.1 .tools/tests.lua --benchmark` for the optional simulated workloads. See [.tools/AUDIT.md](.tools/AUDIT.md) for coverage and measurement limits.
