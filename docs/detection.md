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

## The alerts it raised (confirmed)

All three attacks alerted on the manager. The real records are in [../evidence/wazuh-alerts.txt](../evidence/wazuh-alerts.txt):

| Attack request | Alerted | Rule | Level | ATT&CK |
|---|---|---|---|---|
| `id=1' UNION SELECT user, password FROM users-- -` | yes | 31106 | 6 | T1190 |
| `name=<script>alert(document.cookie)</script>` | yes | 31106 | 6 | T1190 |
| `page=../../../../../../etc/passwd` | yes | 31106 | 6 | T1190 |

Each alert names the Kali agent (`002 / KALI-ATTACKER / 192.168.64.4`), the `web-accesslog` decoder, and the exact attack URL.

**A real triage note:** Wazuh's default ruleset flags all three under the same rule, **31106 "A web attack returned code 200 (success)"**, mapped to **T1190 Exploit Public-Facing Application**. It does not split SQL injection, XSS and traversal into separate signatures out of the box, so the analyst reads the URL in each alert to tell them apart. Writing custom rules to classify each attack type is a planned next step.

To pull the raw records yourself on the manager:

```sh
sudo grep -iE 'sqli|xss_r|etc/passwd' /var/ossec/logs/alerts/alerts.json | tail
```

The dashboard view of the same alerts is under **Threat Hunting**, filtered to the Kali agent.

## Windows endpoint

When the Windows 11 VM is running, the account-tampering commands (`net user ... /add` and `/delete`) raise Windows Security events **4720** (account created) and **4726** (account deleted), which the Wazuh agent forwards from the Security channel, alongside Sysmon process-creation events for `net.exe`.
