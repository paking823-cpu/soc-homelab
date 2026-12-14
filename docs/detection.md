# Detection: the SIEM side

This is what happens after the attack, on the Wazuh manager.

## The pipeline, confirmed

```
DVWA (Docker)  ->  /opt/dvwa-logs/access.log  ->  Wazuh agent (Kali)  ->  manager 192.168.64.2:1514  ->  rules + alerts
```

I confirmed each hop:

- **DVWA writes the request** to the Apache access log. The real attack lines are in [../evidence/access-log-attacks.log](../evidence/access-log-attacks.log).
- **The Kali agent reads the whole file.** Its logcollector `file_status.json` offset equals the access-log size, so every line is picked up — no gap.
- **The agent is connected** to the manager on TCP 1514 (`Connected to the server`).

## The rules that match

The forwarded requests hit Wazuh's built-in web ruleset (`web_appsec_rules` / `web_rules`):

| Attack request | Signature Wazuh matches | Typical rule |
|---|---|---|
| `id=1' UNION SELECT user, password FROM users-- -` | `UNION SELECT`, SQL in a URL | SQL injection / common web attack |
| `name=<script>alert(document.cookie)</script>` | `<script>` in a URL | Cross-site scripting (XSS) |
| `page=../../../../../../etc/passwd` | `../` traversal in a URL | Directory traversal |

## Alert capture

To pull the raw alert records the attacks produced, run this on the manager and read the output:

```sh
sudo sh scripts/wazuh-evidence.sh   # reads /var/ossec/logs/alerts/alerts.json
```

It prints each alert's level, rule id, description and ATT&CK technique for the SQLi, XSS and traversal requests. The dashboard view of the same alerts is under **Threat Hunting**, filtered to the Kali agent.

## Windows endpoint

When the Windows 11 VM is running, the account-tampering commands (`net user ... /add` and `/delete`) raise Windows Security events **4720** (account created) and **4726** (account deleted), which the Wazuh agent forwards from the Security channel, alongside Sysmon process-creation events for `net.exe`.
