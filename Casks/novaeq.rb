cask "novaeq" do
  version "1.0.0"
  sha256 "c80dac649360d596168cc93c7773c5229f4ca58c3ddde5c3dcd2bdb9b2147123"

  url "https://github.com/alessandroros/NovaEQ/releases/download/v#{version}/NovaEQ-#{version}.zip"
  name "NovaEQ"
  desc "Menu bar equalizer and settings for the Arctis Nova Pro Wireless headset"
  homepage "https://github.com/alessandroros/NovaEQ"

  depends_on macos: ">= :sonoma"

  app "NovaEQ.app"

  zap trash: [
    "~/Library/Application Support/NovaEQ",
    "~/Library/Preferences/io.github.alessandroros.novaeq.plist",
  ]

  caveats <<~EOS
    NovaEQ is not notarized by Apple. The first time you open it, macOS will block it:
    go to System Settings → Privacy & Security and click "Open Anyway".
  EOS
end
