---
status: accepted
---

# Office is the volume LTSC edition, not the retail subscription

The owner had a retail Microsoft 365 subscription when Office joined the project in December 2026. We decided to install Office LTSC 2024 from a volume licence instead, for the reason ADR-0002 chose Enterprise: it is the edition on which a Quiet Office can be had through Supported mechanisms alone. Its only update channel ships security and quality fixes and never features, which is the Office form of the pinned feature release in ADR-0003, and its policies are documented for exactly this kind of licence.

## Considered Options

- **Microsoft 365 Personal or Family.** Rejected: consumer plans get Current Channel only, where a version is supported for about a month, so the only pin is an exact build that stops security fixes. Copilot is bundled, and Microsoft documents a per-app checkbox for it but no policy. Nothing the subscription adds (OneDrive storage, Copilot, co-authoring, new features) is wanted.
- **Office Home & Business 2024 (retail perpetual).** Feature-frozen as well, and the fallback had no volume licence been available. Rejected because Microsoft documents only the privacy and telemetry policies for it, leaving the rest to trial, and because activation needs a Microsoft account.

## Consequences

- The project does nothing useful for a retail or subscription Office, and says so.
- Office LTSC 2024 retires on 2029-10-09 with no extended support. Microsoft has promised a successor without naming one; moving to it is a manual change, like moving the Windows feature release.
- Office is installed with the Office Deployment Tool and a configuration file of our own. winget's Office package supplies the tool, but its own configuration installs the subscription product, so ours overrides it.
