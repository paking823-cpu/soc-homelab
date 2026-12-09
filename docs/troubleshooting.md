# Problems I hit

Notes on what broke while building the lab on an Apple Silicon Mac, and the fix for each.

## Kali installer showed a black screen in UTM

On Apple Silicon the default emulated display didn't draw the installer.

**Fix:** set the display card to `virtio-ramfb` and add a serial console for the install. After installing, switch the display to `virtio-gpu-pci` to get the desktop.

## Commands typed into the VM lost characters

Long commands sent as keystrokes into the VM terminal kept dropping characters, dots especially, which broke IPs and file paths.

**Fix:** paste instead of typing (`Ctrl+Shift+V` in the Linux terminal).

## Agent enrollment failed: "Unable to connect to enrollment service :1515"

The agent config was correct. The Wazuh VM had been suspended when the Mac slept, and only the Kali VM had been resumed, so nothing was listening on 1515.

**Fix:** resume the Wazuh VM in UTM. The agent then got a valid key and connected on 1514.

**Lesson:** check the manager is up (and reachable on 1514/1515) before changing agent settings.

## DVWA login failed

`dvwa / p@ssw0rd` is the database login in the container's setup, not the app login.

**Fix:** the DVWA app login is `admin / password` (the documented default for this deliberately vulnerable app).

## SQL injection returned HTTP 500

`1' UNION SELECT user, password FROM users -- ` failed because MySQL's `-- ` comment needs a trailing space and the form stripped it.

**Fix:** end the payload with `#` instead.
