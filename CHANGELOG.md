# @project-version@ (@build-time@)

* Fixed a bug on Retail and WoW Forever where scripts of custom nameplates could get the nameplate of another unit when looking up a nameplate by GUID.
* Added the chat command "/tptp diagnose" for bug reports: it prints information about the nameplates and settings and checks for known problems, either in the chat or in a window from which the text can be copied. See "/tptp help" for further options.
* Fixed a bug where target highlighting, scale and transparency were not applied to the current target after switching from Blizzard's nameplates to Threat Plates.
* Fixed a bug where the previous focus kept its focus color or got the focus highlight back after changing or clearing the focus, if its nameplate was not shown the whole time.
* Fixed a bug where focus highlight and color were not applied to the current focus after switching from Blizzard's nameplates to Threat Plates.
* Fixed a bug where the combo points widget did not show Arcane Charges after switching to the Arcane specialization, if the mage had reloaded the UI with another specialization.
* Fixed a Lua error in the Healer Tracker widget in arenas on TBC Classic, caused by a function for the specialization of opponents that does not exist there.
* Fixed a Lua error in the combo points widget on Death Knights without a specialization, if Blizzard-style combo points were used.
