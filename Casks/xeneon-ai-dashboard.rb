# Aggiornato in automatico dal workflow Release (scripts/update-cask.sh): non cambiare version e sha256 a mano.
cask "xeneon-ai-dashboard" do
  version "1.0.6"
  sha256 "80993dde1cb33339a93f5c05f41e6e01e3234523fdc9c88dbc30681d702f840a"

  url "https://github.com/maurosala/xeneon-ai-dashboard/releases/download/#{version}/XeneonAIDashboard-#{version}.zip"
  name "Xeneon AI Dashboard"
  desc "Dashboard for AI coding agent sessions and quotas on the Corsair Xeneon Edge"
  homepage "https://github.com/maurosala/xeneon-ai-dashboard"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on :macos

  app "XeneonAIDashboard.app"
  binary "#{appdir}/XeneonAIDashboard.app/Contents/Resources/bin/xeneon-ai-dashboard-hook"

  # L'app ha solo la firma ad-hoc (non e' notarizzata): senza togliere la quarantena Gatekeeper la blocca.
  # Poi scrive e carica il LaunchAgent (avvio al login, riavvio dopo un crash), come scripts/install.sh.
  # Se il caricamento non riesce, l'app parte comunque al login successivo.
  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/XeneonAIDashboard.app"],
        must_succeed: false
    mkdir_p "Library/Logs", base: :home
    write_file "Library/LaunchAgents/com.maurosala.xeneon-ai-dashboard.plist", <<~XML, base: :home
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
          <key>Label</key>
          <string>com.maurosala.xeneon-ai-dashboard</string>
          <key>ProgramArguments</key>
          <array>
              <string>{{appdir}}/XeneonAIDashboard.app/Contents/MacOS/XeneonAIDashboard</string>
          </array>
          <key>RunAtLoad</key>
          <true/>
          <key>KeepAlive</key>
          <dict>
              <key>SuccessfulExit</key>
              <false/>
          </dict>
          <key>ProcessType</key>
          <string>Interactive</string>
          <key>StandardErrorPath</key>
          <string>/Users/{{user}}/Library/Logs/XeneonAIDashboard.log</string>
      </dict>
      </plist>
    XML
    run "/bin/launchctl",
        args:         ["load", "-w", "/Users/{{user}}/Library/LaunchAgents/com.maurosala.xeneon-ai-dashboard.plist"],
        must_succeed: false
  end

  uninstall launchctl: "com.maurosala.xeneon-ai-dashboard",
            quit:      "com.maurosala.xeneon-ai-dashboard"

  zap trash: [
    "~/Library/Application Support/XeneonAIDashboard",
    "~/Library/Logs/XeneonAIDashboard.log",
  ]

  caveats <<~EOS
    To connect the dashboard to Claude Code, Codex and Antigravity:
      xeneon-ai-dashboard-hook setup

    It shows the changes to ~/.claude/settings.json, ~/.codex/hooks.json and ~/.gemini/config/hooks.json and asks
    before writing them. Then open Codex and run /hooks to approve its hooks; in Antigravity the hooks apply to
    new conversations.

    Before uninstalling, remove the hooks and restore your status line (without teardown the hooks
    do nothing, but the Claude Code status line stays empty):
      xeneon-ai-dashboard-hook teardown
      brew uninstall --cask xeneon-ai-dashboard
  EOS
end
