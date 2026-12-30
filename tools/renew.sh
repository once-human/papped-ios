#!/bin/zsh
# Keeps Papped opening on your iPhone, over Wi-Fi or a cable.
#
# A free Apple account signs an app for 7 days. This builds it again with a fresh 7-day pass. Your data stays.
#
#   tools/renew.sh --daily   copy the last commit to ~/Developer/papped-renew and check it every day at 13:30
#   tools/renew.sh --stop    stop checking
#
# The copy means a half-finished change never lands on the phone. Run --daily again after each release.
set -eu
home=~/Developer/papped-renew job=in.onkaryaglewad.papped.renew id=com.papped.circle.prototype
agent=~/Library/LaunchAgents/$job.plist log=~/Library/Logs/papped-renew.log
passes=~/Library/Developer/Xcode/UserData/"Provisioning Profiles"
say() { print "$(date '+%F %T')  $*" }

if [[ ${1:-} == --stop ]]; then
  launchctl bootout gui/$UID/$job 2>/dev/null || true
  rm -f "$agent"; say "Daily renewal is off"; exit 0
fi
if [[ ${1:-} == --daily ]]; then
  cd "${0:A:h}/.."
  mkdir -p $home; rm -rf $home/app.new; mkdir $home/app.new
  git archive HEAD | tar -x -C $home/app.new
  # The example photos are private, so they aren't in git.
  [[ -d Papped/Resources/Mine.xcassets ]] && cp -R Papped/Resources/Mine.xcassets $home/app.new/Papped/Resources/
  rm -rf $home/app; mv $home/app.new $home/app; cp tools/renew.sh $home/renew.sh; chmod +x $home/renew.sh
  [[ -n ${2:-} ]] && print $2 > $home/phone
  launchctl bootout gui/$UID/$job 2>/dev/null || true
  rm -f "$agent"; plutil -create xml1 "$agent"
  plutil -insert Label -string $job "$agent"
  plutil -insert ProgramArguments -json "[\"$home/renew.sh\",\"--if-due\"]" "$agent"
  plutil -insert StartCalendarInterval -json '{"Hour":13,"Minute":30}' "$agent"
  plutil -insert Nice -integer 10 "$agent"
  plutil -insert StandardOutPath -string "$log" "$agent"
  plutil -insert StandardErrorPath -string "$log" "$agent"
  launchctl bootstrap gui/$UID "$agent"
  say "Daily renewal is on. It writes to $log"; exit 0
fi

cd $home
app=build/Build/Products/Release-iphoneos/Papped.app
left() { # Days left on the last copy that reached the phone.
  local until; until=$(cat installed-until 2>/dev/null) || { print 0; return }
  print $(( ( $(date -juf '%Y-%m-%dT%H:%M:%SZ' "$until" +%s) - $(date +%s) ) / 86400 ))
}
failed() { # Only bother anyone once it's close to running out.
  say "$1"
  if (( $(left) < 2 )); then
    osascript -e 'display notification "Unlock your iPhone on the same Wi-Fi as this Mac, or plug it in." with title "Papped on your iPhone stops opening soon"' || true
  fi
  exit 1
}
if [[ ${1:-} == --if-due ]] && (( $(left) >= 4 )); then say "Nothing to do: $(left) days left"; exit 0; fi

phone=$(cat phone 2>/dev/null) || failed "No iPhone chosen. Run tools/renew.sh --daily with its id."
xcrun devicectl device info details --timeout 30 --device $phone > /dev/null 2>&1 || failed "The iPhone isn't reachable. Will try again tomorrow."

# Xcode keeps using a pass until it runs out, so set Papped's old ones aside. Other apps' passes aren't touched.
aside=$(mktemp -d)
for p in "$passes"/*.mobileprovision(N); do
  [[ $(security cms -D -i "$p" 2>/dev/null | plutil -extract Entitlements.application-identifier raw - 2>/dev/null) == *.$id(|.widget) ]] && mv "$p" "$aside/"
done
if ! xcodebuild -project app/Papped.xcodeproj -scheme Papped -configuration Release -destination generic/platform=iOS \
     -derivedDataPath build -allowProvisioningUpdates build > build.log 2>&1; then
  for p in "$aside"/*(N); do mv "$p" "$passes/"; done
  failed "Couldn't build it: $(grep -E 'error:' build.log | sort -u | head -5)"
fi
# The app and its widget each have a pass. Whichever runs out first counts.
until=$(for p in $app/embedded.mobileprovision $app/PlugIns/*/embedded.mobileprovision; do security cms -D -i $p 2>/dev/null | plutil -extract ExpirationDate raw -; done | sort | head -1)
xcrun devicectl device install app --timeout 90 --device $phone $app > install.log 2>&1 || failed "Built, but it didn't reach the iPhone: $(tail -3 install.log)"
print $until > installed-until
say "Renewed. Works until $until"
