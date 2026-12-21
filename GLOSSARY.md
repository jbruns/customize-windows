# Customize-Windows

How to get a Windows client machine that stays out of its owner's way, using only what Microsoft documents and supports.

## Language

**Annoyance**:
Anything Windows, Office or Firefox does unprompted that interrupts the owner or serves its maker rather than the owner: ads, suggestions, consumer content, Unsolicited AI, preinstalled apps, optional telemetry, setup friction, browser nags, pushes towards cloud storage, restarts the owner did not choose, and services or features the owner never uses.
_Avoid_: Bloat, crapware

**Unsolicited AI**:
An AI feature that appears, runs or acts without the owner asking for it. Always an Annoyance. AI software the owner chooses to install is not.
_Avoid_: AI bloat, Copilot (as a catch-all)

**Quiet**:
The state of a machine with no Annoyances. Quiet is the goal of this project; it says nothing about security posture or how the shell looks.
_Avoid_: Debloated, optimised, tweaked

**Personalisation**:
The owner's taste in how the shell looks and behaves (taskbar, menus, Explorer). Not an Annoyance, and not part of Quiet. Software that serves it can be in the Loadout; the project installs it and does nothing more. The one Personalisation setting the project applies is the folder Office saves to by default, when the owner names one.
_Avoid_: Tweaks, customisation

**Provisioning**:
Making a Quiet machine useful to its owner: activation, optional features, and installing the Driver set, Office and the Loadout. Part of the install procedure but separate from Quiet.
_Avoid_: Setup

**Driver set**:
The drivers an owner supplies for one machine because Windows does not provide them, either on its install media or through Windows Update. The owner's choice and the owner's files: the project carries them to the machine and keeps none itself. A driver that comes only as a program to run is not in it, and is the owner's own business.
_Avoid_: Driver pack, driver injection

**Office**:
Microsoft's desktop Office apps, in the volume-licensed long-term servicing edition. The project makes it Quiet; a machine has it only if its owner asks for it. Not part of the Loadout.
_Avoid_: Microsoft 365, M365, O365

**Loadout**:
The declared set of software a machine should have. It is the owner's choice: Stable and Supported mechanism govern what the project does to Windows, not what the Loadout contains. Firefox is the one Loadout package the project also makes Quiet.
_Avoid_: SWL, software list, manifest

**Shell patcher**:
Software that changes the shell by modifying Explorer's undocumented internals. Allowed in the Loadout, marked as such there, and the first thing to remove when a Windows update misbehaves.
_Avoid_: Shell replacement, tweaker

**Stable**:
A machine that still installs security updates automatically, keeps the protections Windows ships with turned on, and returns to Windows' defaults when the Overlay is removed. Quiet is never bought at the cost of Stable.
_Avoid_: Optimised, lean

**Supported mechanism**:
A configuration route that Microsoft, or Mozilla for Firefox, documents for the purpose: policy, answer files, and app, feature and service management. Component removal, image modification and undocumented settings are not Supported mechanisms.
_Avoid_: Hack, tweak, registry fix

**Baseline**:
Microsoft's published Security Baseline for a Windows release, applied as a whole. This project does not apply it.
_Avoid_: Hardening, SCT

**Protection**:
The few security settings worth having on a home machine that Windows does not turn on by default. Carried in the Overlay; not part of Quiet.
_Avoid_: Hardening, lockdown

**Overlay**:
This project's own set of policy settings, covering Quiet and Protection. It is the only policy layer the project applies.
_Avoid_: Custom GPO, tweaks

**Target**:
The kind of machine this project supports: an Enterprise edition of the current Windows 11 release or the final Windows 10 release, owned and administered by one person.
