# King Glance — iOS

The remote control: sign in, discover Rokus on the local network, pair with a
6-digit code, then edit groups and device settings from any network.

**Build requirement:** this folder is authored on Linux, so it cannot be compiled
here. It targets Xcode 16 / iOS 18 on a Mac. The project is described in
`project.yml` (XcodeGen) so the `.xcodeproj` can be generated from text rather
than checked in.

Planned pieces:

- `project.yml` — XcodeGen spec, generated on the Mac
- Local network discovery of Roku ECP endpoints (SSDP, port 1900 / HTTP 8060)
- `NSLocalNetworkUsageDescription` + multicast entitlement for SSDP
- Supabase client: sign in, `claim_pairing_code`, groups CRUD, media upload

Nothing here yet — waiting on the standby-mode question (clock / photo frame /
active group) since it determines the settings screen.
