# Writes tested

Each write and delete of scripts/write-places.txt (the keys of `python3 -I scripts/write-places.py --list`, then where the write lands), with the test that proves it stays inside its place or is refused outside it (Lesson 2026-11-04 planner). The place column is copied from the write list.

How the tests prove it. The file tests run in a throwaway tree under TestTemp.root and compare the whole tree before and after: the write may add or change only the paths it names, everything else must stay byte for byte. Preferences, the login item and the launch cleanups live in the app target, which the test target cannot link; their tests read the source and check that every such call goes to the one place the list names. The three debug writes are not in a release build.

| Write | Place | Test | File |
|---|---|---|---|
| `a19b15ccf776` | debug flag only: --live-snapshot <folder> given on the command line | n/a: built only into debug builds and run only with a debug flag; a release build has no such write | none |
| `1149e22fb687` | debug flag only: --live-snapshot <folder>, live-panel.png | n/a: built only into debug builds and run only with a debug flag; a release build has no such write | none |
| `7acc7e92a297` | debug build only: --snapshot <folder> | n/a: built only into debug builds and run only with a debug flag; a release build has no such write | none |
| `e596454fde0b` | data folder: old sessions/<id>.json files | `theScanDeletesOnlyOldFeedFilesInsideTheSessionsFolder`, `scanDeletesTmpFilesACancelledHookLeft` | WritePlacesTests.swift, AccessTests.swift |
| `9e1919e4d488` | data folder: sessions/ files that are not regular files or too large | `theScanDeletesOnlyOldFeedFilesInsideTheSessionsFolder`, `openSessionsTiming` | WritePlacesTests.swift, FeedTests.swift |
| `5a8db44eec2a` | data folder: limits.json folder | `theFeedReaderWritesOnlyLimitsJSONInItsDataFolder` | WritePlacesTests.swift |
| `cb3744f24431` | data folder: limits.json | `theFeedReaderWritesOnlyLimitsJSONInItsDataFolder`, `limitsFileIsWrittenOnChangesAndAtMostOnceAMinuteOtherwise` | WritePlacesTests.swift, WindowsTests.swift |
| `33cbf38d5cbb` | data folder: statusline-before.json | `installAndRemoveTouchOnlyTheirOwnFiles`, `installChainsAndUninstallRestoresInATempSettingsFile` | WritePlacesTests.swift, FeedTests.swift |
| `874a25d7adbd` | data folder: sessions/ on Install | `installAndRemoveTouchOnlyTheirOwnFiles` | WritePlacesTests.swift |
| `e862e50d3ed4` | data folder: hook.sh on Install and repair | `installAndRemoveTouchOnlyTheirOwnFiles`, `anInstalledOlderScriptIsBroughtToTheCurrentOneKeepingItsCommand` | WritePlacesTests.swift, FeedTests.swift |
| `091c14b0ac5d` | settings folder: settings.json, deleted on Remove only when Install created it and nothing else is in it | `removeDeletesTheSettingsFileInstallCreated`, `aDanglingLinkStaysALinkAfterRemoveInTheAppAndInTheScript` | AccessTests.swift |
| `bacd61a58dce` | data folder: sessions/ on Remove | `installAndRemoveTouchOnlyTheirOwnFiles` | WritePlacesTests.swift |
| `67b8c0ab38c4` | data folder: hook.sh on Remove | `installAndRemoveTouchOnlyTheirOwnFiles` | WritePlacesTests.swift |
| `a6f1275e3222` | data folder: statusline-before.json on Remove | `installAndRemoveTouchOnlyTheirOwnFiles` | WritePlacesTests.swift |
| `8bcaf8076c5b` | settings folder: the folder of settings.json, on Install (the one named write into the user's config) | `installMakesOnlyTheSettingsFolderItselfNeverAFolderALinkPointsInto`, `installAndRemoveTouchOnlyTheirOwnFiles` | HardeningTests.swift, WritePlacesTests.swift |
| `c2aea25fafab` | data folder: remove.sh when nothing is installed | `installAndRemoveTouchOnlyTheirOwnFiles`, `theRemoveScriptIsWrittenForAnEntryAnOlderVersionInstalled` | WritePlacesTests.swift, AccessTests.swift |
| `ffcfd02fbabd` | data folder: remove.sh folder | `installAndRemoveTouchOnlyTheirOwnFiles`, `aRemoveScriptThatCannotBeWrittenIsReported` | WritePlacesTests.swift, HardeningTests.swift |
| `244aa58826d8` | data folder: remove.sh | `installAndRemoveTouchOnlyTheirOwnFiles`, `removeScriptPutsEverythingBackWithoutTheApp` | WritePlacesTests.swift, AccessTests.swift |
| `2142234466f8` | data folder: sessions/ after the last Remove | `installAndRemoveTouchOnlyTheirOwnFiles` | WritePlacesTests.swift |
| `db2984d16e1c` | temp folder (0.1.18 leftovers, at launch) or data folder reopen/: a script that never ran or an expired stub inside a tokenpanda-reopen-* folder (Reopen.removeLeftovers) | `stubsStayThirtyDaysAndUnrunScriptsGo` | RestoreTests.swift |
| `01d034f8a185` | temp folder (0.1.18 leftovers, at launch) or data folder reopen/: the delete inside the Reopen cleanup (Reopen.removeLeftovers) | `leftoverReopenFoldersOlderThanTenMinutesAreDeleted`, `reopenTempFolderFollowsTMPDIR` | RestoreTests.swift, LaunchTests.swift |
| `e057ea2b6816` | data folder: restore.json folder | `recordsAreWrittenOnlyToTheirOwnFile` | WritePlacesTests.swift |
| `7dd20ab2baa0` | data folder: restore.json | `recordsAreWrittenOnlyToTheirOwnFile`, `roundTripsOwnerOnly` | WritePlacesTests.swift, RestoreTests.swift |
| `f4f0d18633b1` | data folder: weeks.json folder | `recordsAreWrittenOnlyToTheirOwnFile` | WritePlacesTests.swift |
| `c6d87d58e02e` | data folder: weeks.json | `recordsAreWrittenOnlyToTheirOwnFile`, `recordsThatCannotBeWrittenReturnTheError` | WritePlacesTests.swift, HardeningTests.swift |
| `6f4c4ddbf7ea` | test and debug only: Snapshot.writeScreen, PNGs for the snapshot tests and docs | `theSnapshotWriterWritesOnlyTheFileItIsGiven` | WritePlacesTests.swift |
| `c26f80bc83b9` | temp folder: where Reopen.tempFolder() is decided (TMPDIR first) | `reopenTempFolderFollowsTMPDIR` | LaunchTests.swift |
| `2b16811a56d2` | temp folder: the system's, when TMPDIR is not set | `reopenTempFolderFollowsTMPDIR` | LaunchTests.swift |
| `fffc8367ec7f` | temp folder (0.1.18 leftovers, at launch) or data folder reopen/: Reopen.removeLeftovers, deletes only tokenpanda-reopen-* folders directly in the folder it is given | `leftoverReopenFoldersOlderThanTenMinutesAreDeleted` | RestoreTests.swift |
| `f5f529986d79` | data folder: reopen/, deletes tokenpanda-reopen-* folders older than the age limit, at launch | `reopenCleanupRunsOnlyOnTheReopenFolders`, `reopenFoldersAreMadeUnderTheDataFolderAndCleanedThere` | WritePlacesTests.swift, ReopenFixTests.swift |
| `0c3a1fe9bd49` | temp folder: deletes the tokenpanda-reopen-* folders 0.1.18 and earlier left there, older than the age limit, at launch | `reopenCleanupRunsOnlyOnTheReopenFolders`, `reopenTempFolderFollowsTMPDIR` | WritePlacesTests.swift, LaunchTests.swift |
| `eaa2c0c92695` | data folder: restore.json when Reopen is switched off | `restoreJSONIsDeletedOnlyWhenReopenIsSwitchedOff` | WritePlacesTests.swift |
| `8831552a641f` | data folder: sessions/ at launch, only while an entry is installed | `theSessionsFolderIsMadeOnlyWhileAnEntryIsInstalled` | ReopenFixTests.swift |
| `6a2bd5a1a8de` | data folder: reopen/, deletes old tokenpanda-reopen-* folders before a Reopen | `reopenFoldersAreMadeUnderTheDataFolderAndCleanedThere` | ReopenFixTests.swift |
| `f8559668325e` | data folder: reopen/, mode 0700 | `reopenFoldersAreMadeUnderTheDataFolderAndCleanedThere` | ReopenFixTests.swift |
| `129a5259fc1d` | data folder: reopen/tokenpanda-reopen-<uuid>/, the Reopen folder, mode 0700 | `reopenFoldersAreMadeUnderTheDataFolderAndCleanedThere` | ReopenFixTests.swift |
| `b0a2e6cce37e` | data folder: reopen/tokenpanda-reopen-<uuid>/<id>.command, one start script per session, mode 0600 then 0700 | `reopenFoldersAreMadeUnderTheDataFolderAndCleanedThere` | ReopenFixTests.swift |
| `1c04cf102c14` | data folder: a start script that could not be made executable, in the Reopen folder | `reopenFoldersAreMadeUnderTheDataFolderAndCleanedThere`, `aFolderThatCannotBeMadeIsSaidForEach` | ReopenFixTests.swift |
| `f0ea1bf8dbec` | data folder: the Reopen folder again when no script could be written into it | `reopenFoldersAreMadeUnderTheDataFolderAndCleanedThere`, `aSessionWhoseFolderIsGoneIsSkippedAndSaidSo` | ReopenFixTests.swift |
| `f36f61c87cf5` | system setting: the login item (SMAppService main app), on the Open at login switch only | `theLoginItemIsChangedOnlyByTheOpenAtLoginSwitch` | WritePlacesTests.swift |
| `cc8bff341f65` | app preferences (defaults domain dev.tokenpanda.app): hiddenItemHintShown, once | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `63abce61ce3d` | app preferences (defaults domain dev.tokenpanda.app): the status line command before Install, per settings folder | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `249d8108046e` | app preferences (defaults domain dev.tokenpanda.app): the refresh interval before Install, per settings folder | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `a925545dd37a` | app preferences (defaults domain dev.tokenpanda.app): the stored command removed on Remove | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `a00ed6841f76` | app preferences (defaults domain dev.tokenpanda.app): the stored refresh interval removed on Remove | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `f97bddc84e37` | app preferences (defaults domain dev.tokenpanda.app): reopenApp, the Settings pop-up | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `5b1397dc6508` | app preferences (defaults domain dev.tokenpanda.app): the Settings switches | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `9ac41d1b72ab` | app preferences (defaults domain dev.tokenpanda.app): the time of the last nudge per kind, set or cleared | `preferencesAreWrittenOnlyToTheAppsOwnDomain` | WritePlacesTests.swift |
| `155006e55aa6` | data folder: sessions/, made by the status line script if missing | `theStatusLineScriptWritesOnlyInsideItsFolder` | WritePlacesTests.swift |
| `8b6183cf2984` | data folder: sessions/<session id>.json, written by the status line script on each run | `theStatusLineScriptWritesOnlyInsideItsFolder`, `hookScriptWritesOneFilePerSession`, `hookScriptQuotesAnyDataFolderPath` | WritePlacesTests.swift, FeedTests.swift, HardeningTests.swift |
| `83a425572b19` | data folder: sessions/latest.json, written by the status line script when the payload carries no session id | `theStatusLineScriptWritesOnlyInsideItsFolder` | WritePlacesTests.swift |

Two writes have a test of their place but not of the branch itself: `1c04cf102c14` and `f0ea1bf8dbec` run only when a start script cannot be written into a Reopen folder the same call just made, which no test can bring about without a failing disk. The tests prove that the folder they delete in, and the file, are the new tokenpanda-reopen folder under the data folder's reopen/ and the script inside it, and that a Reopen that writes no script leaves no folder behind.
