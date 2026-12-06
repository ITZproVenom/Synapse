# Synapse

**Your models. Your tools. One iPhone workspace.**

[GPLv3](LICENSE) · [Build guide](BUILDING.md) · [Releases](https://github.com/ITZproVenom/Synapse/releases)

Synapse is an iOS-focused fork of [OpenMinis](https://github.com/OpenMinis/OpenMinis). It keeps the agent runtime and on-device tools, while giving them a new interface: a home that gets you into the work, a place to pick up conversations, and a dock for the tools you actually use.

## What’s inside

- **Bring your own model.** Use supported providers such as Claude, GPT, and Gemini. Account sign-in and API-key options depend on the provider and build.
- **A real Alpine terminal.** The iOS app inherits OpenMinis’s iSH-based Linux environment. It runs on the device, not on a rented server, and isn’t an unrestricted iOS system shell.
- **Browser, skills, and workspaces.** Browse alongside a task, reuse workflows, and keep different projects in separate workspaces.
- **A new iPhone layout.** The redesign in progress separates Home, Sessions, and Tools, with reworked chats and compact browser and terminal controls. It uses the clear Liquid Glass style on supported iOS versions, with a solid fallback for accessibility.

## Try it or build it

The redesigned iPhone build is in development. Check [Synapse Releases](https://github.com/ITZproVenom/Synapse/releases) for published builds. An unsigned build passing CI is not an installable release.

```sh
git clone --recurse-submodules https://github.com/ITZproVenom/Synapse.git
cd Synapse
```

Follow the iOS section of [BUILDING.md](BUILDING.md) from that checkout. The guide uses upstream project names and covers the Mac toolchain, native dependencies, and signing. The inherited Android source remains in the tree; the current redesign is for iPhone.

## What stays on the device?

Alpine runs locally. If you choose a cloud model, the prompt and any context you send go to that provider. Device integrations also depend on the permissions you grant. Share only what the task needs.

## Credits

Synapse builds on **[OpenMinis](https://github.com/OpenMinis/OpenMinis)**, its contributors, [iSH](https://github.com/ish-app/ish), the upstream [ARM64 iSH fork](https://github.com/OpenMinis/ish-arm64), and [Alpine Linux](https://alpinelinux.org). Synapse is distributed under the [GNU GPL v3](LICENSE). See [third-party notices](THIRD_PARTY_LICENSES.md) for the full list.
