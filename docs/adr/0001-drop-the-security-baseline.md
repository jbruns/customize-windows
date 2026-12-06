---
status: accepted
---

# Drop the Security Baseline; carry a few protections in the Overlay

The project used to apply Microsoft's whole Baseline and then lay the Overlay on top. A read of the 26H2 v2 Baseline package (December 2026) showed that on a home machine most of it is inert (Internet Explorer, domain-only and audit settings) or already a Windows default, that it does almost no quieting, and that it causes friction well beyond the Xbox services the script used to undo: Game Bar capture off, USB drives read-only, sleep states disabled, SmartScreen with no bypass, silent firewall blocks, automatic sample upload, and UEFI-locked virtualisation security. We no longer apply the Baseline. The Overlay carries a short Protection section instead.

## Considered Options

- **Keep the whole Baseline and grow the undo list.** Rejected: the undo list has to be re-audited against every Windows release, and the script needs download and release-matching logic that had already broken.
- **Drop the Baseline and add nothing.** Rejected: a handful of its settings are high-value and low-friction at home (Defender attack surface reduction rules, network protection, unwanted-app blocking, LLMNR off, AutoPlay off, Enhanced Phishing Protection, lock on idle).

## Consequences

- The Overlay is the only policy layer. Nothing is downloaded from Microsoft at apply time except LGPO.
- Machines set up under the old approach still carry Baseline settings; the Overlay does not remove them.
- New Baseline releases are worth skimming for Protection candidates, but nothing depends on them.
