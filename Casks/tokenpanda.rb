# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# The cask for the tap repository tokenpandadev/homebrew-tap, copied there as Casks/tokenpanda.rb.
# It mirrors the live tap cask: each release sets version to the tag and sha256 to the one in the
# tokenpanda-<version>.zip.sha256 in the draft release (the notarised zip scripts/release-upload.sh put there), here and in the tap.
cask "tokenpanda" do
  version "0.1.20"
  sha256 "ff2dd49b1286fb00c863505d0b1c7f2efdc3a32b6dd350db32441c62aba5f258"

  url "https://github.com/tokenpandadev/tokenpanda-app/releases/download/v#{version}/tokenpanda-#{version}.zip"
  name "tokenpanda"
  desc "Menu bar pace for Claude Code plan windows, and the Mac's own figures"
  homepage "https://tokenpanda.dev"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "tokenpanda.app"

  uninstall quit: "dev.tokenpanda.app"

  # The app's own Remove runs first, in zap only: uninstall directives also run on every upgrade and would strip
  # the status line entry each time. It is remove.sh, which the app writes into its data folder at Install and
  # Remove, not the app binary: Homebrew before 7.0.10 deletes the app before it runs a zap script. The script
  # lives until the trash step below. It is the same Remove as `tokenpanda --remove-status-line`, in sh, with
  # osascript for the JSON edit and plutil as the fallback.
  # must_succeed: when a remove.sh from 0.1.19 on cannot take the entry out (settings.json not readable or a folder
  # on its way not searchable, no room or rights to write the edit, no temp file, or the file changed by another
  # writer meanwhile), the zap stops before the trash step and the entry keeps its hook.sh (VM test 24.11.2026).
  zap script: {
        executable:   "/bin/sh",
        args:         ["-c", '[ ! -f "$0" ] || /bin/sh "$0"',
                       File.expand_path("~/Library/Application Support/dev.tokenpanda.app/remove.sh")],
        must_succeed: true,
      },
      trash:  [
        "~/Library/Application Support/dev.tokenpanda.app",
        "~/Library/Preferences/dev.tokenpanda.app.plist",
      ]

  caveats <<~EOS
    brew uninstall --zap removes the status line entry and puts back the one
    you had before, once tokenpanda 0.1.9 or later has run at least once.
    With a plain brew uninstall, first open tokenpanda's Settings tab and
    click "Remove the status line entry".
    If the zap stops with a tokenpanda error, tokenpanda's data folder was
    kept and the status line entry in the settings.json it names may still
    be there: run the zap again (when the error says it could not read or write, first make
    that settings.json and its folder readable and writable), or click
    "Remove the status line entry" in Settings, which needs the same.
    If Open at login was on when you zap tokenpanda, a "tokenpanda" row
    can stay in System Settings, General, Login Items (Login Items &
    Extensions from macOS 15), and macOS can still show "Login Item Added"
    for it at the next login. It starts nothing; the minus button below
    the list removes the row.
  EOS
end
