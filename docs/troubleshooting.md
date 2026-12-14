# Problems I hit

Notes on what broke while building the lab on an Apple Silicon Mac, and the fix for each. These are the real ones, in the order they cost me the most time.

## Attacks logged in as HTTP 302 and detected nothing

My first attack runs sent the SQLi, XSS and traversal requests straight at the DVWA URLs with no session. Every one returned **HTTP 302** and redirected to `login.php`. The payloads never reached the vulnerable code, so the access log showed redirects and the SIEM had nothing real to alert on.

**Fix:** drive DVWA the way a browser does, through one cookie jar:

1. GET `login.php`, scrape the `user_token`, then POST the login with that token. Success redirects to `index.php`.
2. POST `security.php` with `security=low` and its token to set the security cookie.
3. Then send the attacks. They return **200** and the payloads work.

This is in [../scripts/run-attacks.sh](../scripts/run-attacks.sh). It is the fix that turned the whole project from "looks like an attack" into real, detected activity.

## The DVWA container would not start a second time

After the first run, `docker start dvwa` failed with `cannot open /var/www/mysql_init.sql: No such file`. The image's entrypoint seeds the database and then **deletes the seed file**, so it only ever works on a fresh container.

**Fix:** recreate the container from the image each time instead of starting the old one ([../scripts/dvwa-up.sh](../scripts/dvwa-up.sh)). The same script also publishes port 80 and bind-mounts the Apache log to `/opt/dvwa-logs`, which an earlier manual `docker run` had left out.

## Path traversal needed six `../`, not four

`?page=../../../../etc/passwd` returned the page with no file content. From the DVWA `vulnerabilities/fi/` directory the filesystem root is six levels up, so `?page=../../../../../../etc/passwd` (or the absolute `?page=/etc/passwd`) is what actually returned `/etc/passwd`.

## The DVWA log source was configured twice

The Kali agent's `ossec.conf` had two identical `localfile` blocks pointing at `/opt/dvwa-logs/access.log`. Every web event was read and forwarded twice, which would double every web alert on the manager.

**Fix:** remove the duplicate block and `systemctl restart wazuh-agent`. I keep one `localfile` for the access log.

## Sysmon was running but not reaching the SIEM

Sysmon was installed and logging on Windows, but nothing from it showed up in Wazuh. The agent's `ossec.conf` only listed the Application, Security and System event logs.

**Fix:** add an `eventchannel` block for `Microsoft-Windows-Sysmon/Operational` to the Windows agent config and restart `WazuhSvc`. The agent log then shows `Analyzing event log: 'Microsoft-Windows-Sysmon/Operational'`.
**Lesson:** installing a sensor is not the same as onboarding it. Check the agent log for each source.

## Agent enrollment failed: "Unable to connect to enrollment service :1515"

The agent config was correct. The Wazuh VM had been suspended when the Mac slept, and only the Kali VM had been resumed, so nothing was listening on 1515.

**Fix:** resume the Wazuh VM in UTM. The agent then got a valid key and connected on 1514.
**Lesson:** check the manager is up and reachable before changing agent settings.

## Kali installer showed a black screen in UTM

On Apple Silicon the default emulated display did not draw the installer.

**Fix:** set the display card to `virtio-ramfb` and add a serial console for the install. After installing, switch the display to `virtio-gpu-pci` for the desktop.

## DVWA login kept failing by hand

`dvwa / p@ssw0rd` is the database login in the container setup, not the app login. The DVWA **app** login is `admin / password` (the documented default for this deliberately vulnerable app).
