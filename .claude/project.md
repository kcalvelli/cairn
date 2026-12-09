# Cairn Project Context

## OpenSpec Workflow

This project uses **OpenSpec** for Spec-Driven Development (SDD). Use `/opsx:*` skills for changes.

**Key Resources:**
- `openspec/config.yaml` - Project context and rules
- `openspec/specs/` - Feature specifications
- `openspec/changes/` - Active changes (deltas)
- `openspec/discovery/` - Discovery reports and unknowns
- `openspec/glossary.md` - Domain terminology

**Common Skills:**
- `/opsx:new` - Start a new change
- `/opsx:continue` - Create the next artifact
- `/opsx:apply` - Implement tasks
- `/opsx:archive` - Archive completed change

## Overview

Cairn is a **modular NixOS distribution** implemented as a Nix flake library. It provides reusable NixOS and home-manager modules for building customized NixOS systems with opinionated configurations.

**Key Philosophy**: This is a library/framework, not a personal configuration. Design decisions should avoid hardcoding personal preferences or regional defaults.

**For complete architecture details**, see [openspec/specs/](../openspec/specs/)

## Project Structure

```
cairn/
├── flake.nix              # Main flake with inputs and outputs
├── flake.lock             # Locked dependency versions
├── modules/               # NixOS modules
│   ├── default.nix        # Module registry
│   ├── system/            # System configuration (locale, users, etc.)
│   ├── desktop/           # Desktop environment
│   ├── development/       # Development tools
│   ├── gaming/            # Gaming configuration
│   ├── graphics/          # GPU configuration
│   ├── networking/        # Network services (samba, tailscale)
│   ├── pim/               # Personal Information Management (email, calendar, contacts)
│   ├── virtualisation/    # Libvirt, containers
│   └── wayland/           # Wayland compositor
├── home/                  # home-manager modules
│   ├── default.nix        # Home module registry
│   ├── ai/                # AI tools and MCP configuration
│   ├── profiles/          # User profiles (workstation, laptop)
│   ├── secrets/           # agenix secrets management
│   └── wayland/           # Wayland home configuration
├── pkgs/                  # Custom packages
├── devshells/             # Development shells (rust, zig, qml)
├── lib/                   # Library functions
└── scripts/               # Helper scripts and templates
    ├── init-config.sh     # Interactive configuration generator
    └── templates/         # Configuration templates
```

## Module Architecture

### Module Structure Pattern

**ALL modules follow this consistent pattern:**

```
modules/module-name/
├── default.nix           # Core module logic
├── aspect1.nix           # Optional: specific functionality
└── aspect2.nix           # Optional: specific functionality
```

**Example:**
```
modules/networking/
├── default.nix           # Core networking config
├── samba.nix             # Samba-specific config
└── tailscale.nix         # Tailscale-specific config
```

### Module Pattern Rules

1. **Directory-based**: Each module is a directory with `default.nix`
2. **No separate applications.nix**: Package lists stay inline within `config = lib.mkIf cfg.enable { ... }` blocks
3. **Conditional evaluation**: Packages MUST be inside mkIf blocks to avoid evaluating disabled modules
4. **Aspect files**: Additional .nix files in the module directory are imported by default.nix
5. **Helper modules exempt**: Files like `modules/users.nix` that are pure helpers don't follow this pattern

### Module Template

```nix
{ config, lib, pkgs, ... }:
let
  cfg = config.MODULE_NAME;
in
{
  options.MODULE_NAME = {
    enable = lib.mkEnableOption "Description";
    # Additional options...
  };

  config = lib.mkIf cfg.enable {
    # Configuration here

    # Packages inline (NOT in separate file)
    environment.systemPackages = with pkgs; [
      package1
      package2
    ];
  };
}
```

### Module Import Pattern (lib/default.nix)

**CRITICAL**: When adding a new module, you MUST update TWO locations:

1. **Register in modules/default.nix** (flake output):
   ```nix
   flake.nixosModules = {
     myNewModule = ./my-new-module;
   };
   ```

2. **Import in lib/default.nix** (buildModules function):

Modules fall into THREE categories:

**Category 1: Core Modules (Always Imported)**
- Modules that provide options but don't require a `modules.X` flag
- Users configure them directly in `extraConfig`
- Add to `coreModules` list in lib/default.nix

```nix
coreModules = with self.nixosModules; [
  crashDiagnostics  # Always available for extraConfig.hardware.crashDiagnostics
  hardware          # Parent hardware module
  myNewModule       # Add here if always-available
];
```

**Category 2: Flagged Modules (Conditional on modules.X)**
- Modules controlled by `modules.X = true/false` in host config
- Add to `flaggedModules` list in lib/default.nix

```nix
flaggedModules = with self.nixosModules;
  lib.optional (hostCfg.modules.system or true) system
  ++ lib.optional (hostCfg.modules.myNewModule or false) myNewModule;  # Add here
```

**Category 3: Conditional Hardware Modules**
- Modules imported based on hardware.vendor or formFactor
- Add to `conditionalHwModules` with appropriate condition

```nix
conditionalHwModules = with self.nixosModules;
  lib.optional (hostCfg.hardware.vendor or null == "myvendor") myVendorModule;
```

**Decision Guide:**
- **Core**: Module provides optional configuration (like crashDiagnostics) → Add to `coreModules`
- **Flagged**: Module is a major feature users explicitly enable → Add to `flaggedModules`
- **Conditional**: Module auto-enables based on hardware detection → Add to `conditionalHwModules`

**Example: Adding a new "monitoring" module**
```nix
# 1. Create modules/monitoring/default.nix
# 2. Register in modules/default.nix:
flake.nixosModules.monitoring = ./monitoring;

# 3. Import in lib/default.nix (flaggedModules):
++ lib.optional (hostCfg.modules.monitoring or false) monitoring
```

## Key Architectural Decisions

### 1. No Regional Defaults

**Required user configuration:**
- `cairn.system.timeZone` - User MUST set their timezone (no default)
- `cairn.system.locale` - Defaults to en_US.UTF-8 but configurable

**Rationale**: Library shouldn't hardcode regional preferences

### 2. Packages Inline, Not Imported

**WRONG:**
```nix
# default.nix
imports = [ ./applications.nix ];

# applications.nix (imported unconditionally)
environment.systemPackages = [ ... ];
```

**CORRECT:**
```nix
# default.nix
config = lib.mkIf cfg.enable {
  environment.systemPackages = with pkgs; [
    # packages here - only evaluated when enabled
  ];
};
```

### 3. System Reference Pattern

Use `${pkgs.stdenv.hostPlatform.system}` instead of deprecated `${system}`:

```nix
# CORRECT
inputs.something.packages.${pkgs.stdenv.hostPlatform.system}.package-name

# WRONG (deprecated)
inputs.something.packages.${system}.package-name
```

### 4. Home-Manager Integration

- Home modules mirror NixOS module structure
- Use `osConfig.services.ai.enable or false` to check system-level config
- MCP server configuration via `services.mcp-gateway` (from mcp-gateway repo)

## Important Inputs

```nix
inputs = {
  nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  home-manager;
  mcp-gateway;       # MCP Gateway with declarative config module
  mcp-servers-nix;   # MCP server packages (git, github, filesystem, etc.)
  dankMaterialShell; # DMS/Niri shell
  mcp-journal;       # MCP server for journal access
  agenix;            # Secrets management
  lanzaboote;        # Secure boot
  # ... more in flake.nix
}
```

## Common Operations

### Adding a New Module

1. Create `modules/module-name/default.nix`
2. Follow the module template pattern
3. Add to `modules/default.nix` registry:
   ```nix
   flake.nixosModules = {
     module-name = ./module-name;
   };
   ```
4. Keep packages inline within `mkIf` blocks

### Working with Hosts

Host configurations are external (in downstream repos). Cairn prescribes a canonical directory structure:

```
~/.config/nixos_config/           # or any directory
├── flake.nix                     # mkHost helper + nixosConfigurations
├── hosts/
│   ├── <hostname>.nix            # Host config (hostConfig attr set)
│   └── <hostname>/
│       └── hardware.nix          # From nixos-generate-config
├── users/
│   └── <username>.nix            # Per-user config (cairn.users.users.<name>)
└── secrets/                      # Optional: agenix encrypted secrets
```

**Flake pattern** (convention-over-configuration):
```nix
mkHost = hostname: cairn.lib.mkSystem (
  (import ./hosts/${hostname}.nix { lib = nixpkgs.lib; }).hostConfig // {
    configDir = self.outPath;
  }
);
```

**Host config** declares users by name; Cairn resolves `users/<name>.nix` automatically:
```nix
# hosts/myhost.nix
{ lib, ... }:
{
  hostConfig = {
    hostname = "myhost";
    users = [ "alice" "bob" ];  # references users/alice.nix, users/bob.nix
    # ... hardware, modules, extraConfig
  };
}
```

**User config** uses the multi-user interface:
```nix
# users/alice.nix
{ ... }:
{
  cairn.users.users.alice = {
    fullName = "Alice Smith";
    email = "alice@example.com";
    isAdmin = true;
    # homeProfile = "laptop";  # Optional: override host's homeProfile
  };
}
```

**BREAKING**: The old `cairn.user` (singular) and `userModulePath` patterns are removed. See migration notes below.

### Migration from Old Format

1. **`cairn.user` → `cairn.users.users.<name>`**: Replace singular user options with multi-user submodule
2. **`userModulePath` → `users` list**: Replace stringly-typed path with `users = [ "username" ]` in host config
3. **`user.nix` → `users/<name>.nix`**: Move root-level user file to `users/` directory
4. **Add `configDir`**: Add `configDir = self.outPath` when calling `mkSystem`
5. **Host config extraction**: Move inline host configs from flake.nix to `hosts/<hostname>.nix` files

### DevShells

Available development shells:
- `rust` - Rust development with fenix overlay
- `zig` - Zig development with latest Zig
- `qml` - Qt/QML development

Access via: `nix develop .#rust`

### Scripts

- `nix run .#init` - Interactive configuration generator
  - Generates canonical directory structure (`hosts/`, `users/`, `flake.nix`)
  - Prompts for hostname, hardware, modules, timezone
  - Multi-user prompting loop: primary user + optional additional users
  - Per-user files generated at `users/<username>.nix` using `cairn.users.users.<name>`
  - Host configs generated at `hosts/<hostname>.nix` with `users = [ ... ]` list
  - Hardware pre-flight checks (NVIDIA GPU + kernel >= 6.19 warning)
  - Detects system timezone automatically

### Formatting Code

**IMPORTANT for AI Tools**: Always use explicit directory targets when formatting to avoid ambiguity.

**Format all files:**
```bash
nix fmt .              # Explicit current directory (RECOMMENDED)
# OR
./scripts/fmt.sh       # Helper script wrapper
```

**Check formatting (CI/validation):**
```bash
nix fmt -- --fail-on-change .   # Explicit current directory
# OR
./scripts/fmt.sh --check
```

**NEVER use:**
```bash
nix fmt               # NO ARGUMENT - may be ambiguous for AI tools
```

**Technical Details:**
- Formatter: nixfmt-rfc-style via treefmt-nix
- Configuration: flake.nix:149-152
- CI validation: .github/workflows/formatting.yml
- The `.` argument ensures the command targets the current directory tree explicitly

## File Naming Conventions

- Module directories: lowercase, hyphenated (`module-name/`)
- NixOS modules: `modules/module-name/default.nix`
- Home modules: `home/module-name/default.nix`
- Helper scripts: `scripts/script-name.sh`
- Templates: `scripts/templates/name.template`

## Testing & CI

GitHub Actions workflows provide automated testing and validation:

### Core Validation Workflows

**Flake Check** (`.github/workflows/flake-check.yml`)
- Validates flake structure with `nix flake check --all-systems`
- Builds example configuration (example-config) with dry-run
- Triggers: push to master, PRs, manual
- Uses Cachix for build acceleration

**Code Formatting** (`.github/workflows/formatting.yml`)
- Checks Nix code formatting with `nix fmt -- --check`
- Triggers: push to master/PRs on `**.nix` files, manual
- Provides helpful fix instructions on failure

**Test Init Script** (`.github/workflows/test-init-script.yml`)
- Tests `nix run .#init` command functionality
- Triggers: push to master/PRs on `scripts/**` or `flake.nix`, manual

### Build Workflows

**Build DevShells** (`.github/workflows/build-devshells.yml`)
- Builds all development shells (rust, zig, qml, etc.)
- Lists available shells with `nix flake show`
- Triggers: push to master/PRs on `devshells/**`, `devshells.nix`, `flake.*`, manual

### Dependency Management

**Update flake.lock** (`.github/workflows/flake-lock-updater.yml`)
- Weekly automated flake.lock updates (Mondays 6 AM UTC)
- Creates PRs with validation and manual testing instructions
- Runs `nix flake check` for structure validation
- Includes comprehensive PR body with testing requirements
- Triggers: weekly cron schedule, manual

**Update flake.lock (Direct)** (`.github/workflows/flake-lock-updater-direct.yml`)
- Alternative direct-commit workflow (disabled by default)
- Triggers: manual only

### CI Infrastructure

All workflows use:
- DeterminateSystems/nix-installer-action for Nix installation
- DeterminateSystems/magic-nix-cache-action for caching

### Manual Testing

**Important**: CI validates structure but not actual builds. Full build validation may be needed before merging dependency updates.

## AI Module Specifics

The `services.ai.enable` module provides:
- **Tools**: claude-code, gemini, claude-monitor, and other AI assistants
- **MCP Servers** (optional): Enable with `services.ai.mcp.enable = true` (default: true)
- **MCP Gateway**: REST API, MCP HTTP transport, and on-demand tool discovery
- **Dynamic Discovery**: mcp-gateway provides `mcp-gw` CLI for just-in-time tool discovery (99% token reduction)

### MCP Configuration

**Enable/Disable**: MCP servers are enabled by default when `services.ai.enable = true`. To disable:
```nix
{
  services.ai.enable = true;
  services.ai.mcp.enable = false;  # Disable MCP servers
}
```

**Architecture**:

MCP configuration is owned by the **mcp-gateway** external repository (`github.com/kcalvelli/mcp-gateway`). This provides a single source of truth for MCP server definitions:

- **mcp-gateway** provides the home-manager module (`services.mcp-gateway`)
- **cairn** imports mcp-gateway's module and provides server definitions with resolved package paths
- **Config generation**: mcp-gateway generates `~/.mcp.json`, `~/.config/mcp/mcp_servers.json`, and system prompts
- **Pre-packaged servers**: MCP servers from `mcp-servers-nix` overlay (no runtime downloads)
- **Security**: Supports `passwordCommand` for secrets (e.g., GitHub token via `gh auth token`)

```
┌─────────────────────────────────────────────────────────────────┐
│                   cairn (home/ai/mcp.nix)                       │
│  - Imports mcp-gateway's home-manager module                    │
│  - Provides server definitions with resolved nix store paths    │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    mcp-gateway module                           │
│  - Evaluates server declarations                                │
│  - Generates config files                                       │
│  - Configures systemd service                                   │
└─────────────────────────────────────────────────────────────────┘
                              │
              ┌───────────────┼───────────────┐
              ▼               ▼               ▼
        ~/.mcp.json    mcp_servers.json   cairn.md
        (Claude Code)  (mcp-gateway)      (prompt)
```

### MCP Server Categories

**Server definitions are in `home/ai/mcp.nix`, module logic is in mcp-gateway**

1. **Core Tools** (no setup required): time, github†, journal
2. **PIM Integration** (requires PIM module): cairn-mail, mcp-dav
3. **AI Enhancement** (no setup required): context7

Web search is not an MCP server: Claude's built-in `WebSearch` covers it.

**†** github requires `gh auth login` first

### Dynamic Tool Discovery

mcp-gateway provides **`mcp-gw`**, a CLI for on-demand MCP tool discovery. The `mcp-gw` binary, `/mcp-cli` skill, and configuration are fully owned by mcp-gateway — cairn only provides server definitions.

**Key benefit:** 99% token reduction vs loading all tool schemas upfront.

**Integration:** Automatically enabled when `services.ai.enable = true`. The mcp-gateway module generates:
- `~/.mcp.json` - Claude Code native MCP configuration
- `~/.config/mcp/mcp_servers.json` - mcp-gateway configuration
- `~/.config/ai/prompts/cairn.md` - Comprehensive system prompt (auto-injected into Claude Code)
- `~/.gemini/settings.json` - Gemini CLI configuration

**Zero Configuration Required:**
- Claude Code: prompt auto-loaded via `~/.claude/CLAUDE.md` (`@import`)
- Gemini: prompt auto-loaded via `GEMINI_SYSTEM_MD` env var

For `mcp-gw` usage details, see the mcp-gateway repository documentation.

### MCP Gateway

**What is mcp-gateway?**

mcp-gateway is a REST API gateway that exposes cairn MCP servers via OpenAPI endpoints and MCP HTTP transport. It's maintained in its own repository (`github.com/kcalvelli/mcp-gateway`) and provides:

- **REST API** - Tool management and execution via `/api/tools/{server}/{tool}`
- **MCP HTTP Transport** - Native MCP protocol for Claude.ai Integrations and Claude Desktop
- **Web UI Orchestrator** - Visual management interface at `http://localhost:8085`
- **Declarative Config Module** - Generates all MCP configuration files

**Systemd Service:**

mcp-gateway runs as a user service, auto-starting configured MCP servers:

```bash
# Check status
systemctl --user status mcp-gateway

# View logs
journalctl --user -u mcp-gateway -f

# Restart after config changes
systemctl --user restart mcp-gateway
```

**API Endpoints:**

| Endpoint | Description |
|----------|-------------|
| `GET /api/servers` | List all configured MCP servers |
| `PATCH /api/servers/{id}` | Enable/disable a server |
| `GET /api/tools` | List all available tools |
| `POST /api/tools/{server}/{tool}` | Execute a tool |
| `GET /health` | Health check |
| `GET /mcp` | MCP HTTP transport (for Claude.ai) |

**References:**
- **mcp-gateway repository**: `github.com/kcalvelli/mcp-gateway`
- **Server definitions**: `home/ai/mcp.nix` (cairn provides paths, mcp-gateway provides module)
- **System Prompts** (owned by mcp-gateway):
  - `~/.config/ai/prompts/cairn.md` - Comprehensive system prompt (auto-injected into Claude Code)
- **OpenSpec skills**: `.claude/skills/openspec-*/` (installed per-project via `openspec init`)

## Common Patterns

### Checking if AI module is enabled (in home-manager)

```nix
# Check if AI tools are enabled
config = lib.mkIf (osConfig.services.ai.enable or false) {
  # home configuration for AI tools
};

# Check if MCP servers are enabled
config = lib.mkIf (osConfig.services.ai.mcp.enable or false) {
  # home configuration for MCP servers
};
```

### Module imports in flake

```nix
# modules/default.nix
flake.nixosModules = {
  system = ./system;
  desktop = ./desktop;        # Directory, not .nix file
  development = ./development;
};
```

### Using AI tools from nixpkgs

```nix
environment.systemPackages = with pkgs; [
  claude-code
  claude-code-acp
  claude-code-router
  gemini-cli-bin
  antigravity
  openspec
  spec-kit
  opencode  # For local LLM integration
];
```

## Notes for AI Assistants

### Git Workflow for Cairn

**CRITICAL**: Cairn is a flake library consumed by downstream systems. When making changes:

1. **Always push commits before asking the user to rebuild** - The user's system pulls from the remote repository, not your local changes. If you commit but don't push, they cannot rebuild with your changes.

2. **Commit + Push workflow**:
   ```bash
   git add <files> && git commit -m "message" && git push
   ```

3. **Never say "rebuild your system" without first pushing** - Verify with `git status` that your branch is not ahead of origin.

### OpenSpec Workflow

Use `/opsx:*` skills for spec-driven development. Key rules from `openspec/config.yaml`:
- Follow module structure pattern (directory-based with default.nix)
- Keep packages inside mkIf blocks (conditional evaluation)
- Use `${pkgs.stdenv.hostPlatform.system}` not `${system}`
- This is a library - avoid hardcoded personal preferences
- NO regional defaults - users MUST set timezone explicitly
- Register new modules in both `modules/default.nix` and `lib/default.nix`

When uncertain, check `openspec/discovery/unknowns.md`.
