# Customize-Windows

How to get a Windows client machine that stays out of its owner's way, using only what Microsoft documents and supports.

## Language

**Annoyance**:
Anything Windows does unprompted that serves Microsoft rather than the owner: ads, suggestions, consumer content, AI surfaces, preinstalled apps, optional telemetry, setup friction, browser nags, and services or features the owner never uses.
_Avoid_: Bloat, crapware

**Quiet**:
The state of a machine with no Annoyances. Quiet is the goal of this project; it says nothing about security posture or how the shell looks.
_Avoid_: Debloated, optimised, tweaked

**Personalisation**:
The owner's taste in how the shell looks and behaves (taskbar, menus, Explorer). Not an Annoyance, and not part of Quiet.
_Avoid_: Tweaks, customisation

**Provisioning**:
Making a Quiet machine useful to its owner: activation, optional features, software loadout. Part of the install procedure but separate from Quiet.
_Avoid_: Setup, loadout

**Supported mechanism**:
A configuration route that Microsoft documents for the purpose: policy, answer files, and app, feature and service management. Component removal, image modification and undocumented settings are not Supported mechanisms.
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
