# Aggiornato in automatico dal workflow Release (scripts/update-cask.sh): non cambiare version e sha256 a mano.
cask "edge-dashboard" do
  version "1.0.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/maurosala/xeneon-ai-dashboard/releases/download/#{version}/EdgeDashboard-#{version}.zip"
  name "Edge Dashboard"
  desc "Dashboard for AI coding agent sessions and quotas on the Corsair Xeneon Edge"
  homepage "https://github.com/maurosala/xeneon-ai-dashboard"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on :macos

  app "EdgeDashboard.app"
  binary "#{appdir}/EdgeDashboard.app/Contents/Resources/bin/edge-dashboard-hook"

  # L'app ha solo la firma ad-hoc (non e' notarizzata): senza togliere la quarantena Gatekeeper la blocca.
  # Poi scrive e carica il LaunchAgent (avvio al login, riavvio dopo un crash), come scripts/install.sh.
  # Se il caricamento non riesce, l'app parte comunque al login successivo.
  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/EdgeDashboard.app"],
        must_succeed: false
    mkdir_p "Library/Logs", base: :home
    write_file "Library/LaunchAgents/com.maurosala.edge-dashboard.plist", <<~XML, base: :home
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
          <key>Label</key>
          <string>com.maurosala.edge-dashboard</string>
          <key>ProgramArguments</key>
          <array>
              <string>{{appdir}}/EdgeDashboard.app/Contents/MacOS/EdgeDashboard</string>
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
          <string>/Users/{{user}}/Library/Logs/EdgeDashboard.log</string>
      </dict>
      </plist>
    XML
    run "/bin/launchctl",
        args:         ["load", "-w", "/Users/{{user}}/Library/LaunchAgents/com.maurosala.edge-dashboard.plist"],
        must_succeed: false
  end

  uninstall launchctl: "com.maurosala.edge-dashboard",
            quit:      "com.maurosala.edge-dashboard"

  zap trash: [
    "~/Library/Application Support/EdgeDashboard",
    "~/Library/Logs/EdgeDashboard.log",
  ]

  caveats <<~EOS
    Per collegare la dashboard a Claude Code, a Codex e ad Antigravity:
      edge-dashboard-hook setup

    Mostra le modifiche a ~/.claude/settings.json, ~/.codex/hooks.json e ~/.gemini/config/hooks.json e chiede
    conferma prima di scriverle. Poi apri Codex ed esegui /hooks per approvare i suoi hook; in Antigravity gli
    hook valgono per le conversazioni nuove.

    Prima di disinstallare togli gli hook e ripristina la tua status line (senza teardown gli hook
    non fanno nulla, ma la status line di Claude Code resta vuota):
      edge-dashboard-hook teardown
      brew uninstall --cask edge-dashboard
  EOS
end
