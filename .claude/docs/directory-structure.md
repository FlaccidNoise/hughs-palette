# Directory Structure

```text
/
├── CLAUDE.md                    # Master configuration
├── .claude/                     # Agent definitions, skills, hooks, rules, docs
├── project.godot                # Godot project config
├── Makefile                     # Build targets (make help)
├── scripts/                     # GDScript source code
│   ├── main.gd                  # Entry point
│   ├── camera/                  # Camera controller
│   ├── player/                  # Player, skill manager, wand
│   ├── enemies/                 # Base enemy, blob, ranged, megablob, spawner
│   ├── skills/                  # Skill implementations (7 of 36)
│   ├── spells/                  # Projectile physics
│   ├── pickups/                 # Thanks orbs
│   ├── systems/                 # Autoloads (paint, buff, keybind) + non-autoload systems (wave, post-process)
│   ├── level/                   # Arena construction
│   ├── ui/                      # HUD, skill bar
│   └── tools/                   # Asset import utilities
├── scenes/                      # Godot .tscn scene files (mirror scripts/ structure)
├── shaders/                     # GLSL/Godot shaders
├── assets/                      # Art, textures, models
├── addons/                      # KayKit asset packs (4 packs)
├── data/                        # Level configs, balance data
├── resources/                   # Godot .tres resource files
├── docs/                        # Design documents (8 docs + boss plans)
│   ├── decisions/               # Architecture decision log
│   ├── engine-reference/godot/  # VERSION.md for agent version awareness
│   ├── plans/                   # Implementation plans
│   └── superpowers/specs/       # Design specs
├── tests/                       # Test suites (future)
├── prototypes/                  # Throwaway prototypes (future)
└── production/                  # Session state & logs (gitignored, future)
```
