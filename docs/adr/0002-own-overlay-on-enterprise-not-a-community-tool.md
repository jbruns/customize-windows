---
status: accepted
---

# Keep our own Overlay on Enterprise instead of adopting a community tool

In December 2026 we asked whether to retire this project in favour of an existing tool. We decided to support only Enterprise editions, keep the Overlay as the one thing this project maintains, use Microsoft's own app-removal policy where it exists, and use a generated answer file for setup. On Enterprise, the policies that make a machine Quiet are honoured as documented, so a small text Overlay does the whole job through Supported mechanisms.

## Considered Options

- **Sophia Script or Win11Debloat.** Both are readable, maintained and reversible. Rejected because their main value is working around Pro and Home ignoring those policies, which they do with per-user settings outside policy; on Enterprise that is extra surface with no gain.
- **Harden-Windows-Security.** Uses only Microsoft methods, but it is a hardening tool and does not make a machine Quiet.
- **Atlas, ReviOS, tiny11.** Rejected: they remove components or modify the image.
- **Supporting Pro or Home.** Rejected: many of the Overlay's policies are silently ignored there, so the project could not keep its "Supported mechanisms only" rule.

## Consequences

- The project does nothing useful on Pro or Home, and says so.
- The answer file is generated with the Schneegans unattend generator and then committed; it handles setup only. Everything that makes a machine Quiet stays in the Overlay.
- If Microsoft stops honouring these policies on Enterprise, or brings them to Pro, this decision is worth reopening.
