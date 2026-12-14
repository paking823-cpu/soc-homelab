# Detection: the SIEM side

This is what happens after the attack, on the Wazuh manager.

## The pipeline

```
DVWA (Docker)  ->  /opt/dvwa-logs/access.log  ->  Wazuh agent (Kali)  ->  manager 192.168.64.2:1514  ->  rules + alerts
```

Each hop:

- **DVWA writes the request** to the Apache access log. The attack lines are in [../evidence/access-log-attacks.log](../evidence/access-log-attacks.log).
- **The Kali agent reads the whole file.** Its logcollector `file_status.json` offset equals the access-log size, so every line is picked up.
- **The agent is connected** to the manager on TCP 1514 (`Connected to the server`).

## The alerts it raised

All three attacks alerted on the manager. The records are in [../evidence/wazuh-alerts.txt](../evidence/wazuh-alerts.txt):

| Attack request | Alerted | Rule | Level | ATT&CK |
|---|---|---|---|---|
| `id=1' UNION SELECT user, password FROM users-- -` | yes | 31106 | 6 | T1190 |
| `name=<script>alert(document.cookie)</script>` | yes | 31106 | 6 | T1190 |
| `page=../../../../../../etc/passwd` | yes | 31106 | 6 | T1190 |

Each alert names the Kali agent (`002 / KALI-ATTACKER / 192.168.64.4`), the `web-accesslog` decoder, and the exact attack URL.

![Wazuh Threat Hunting: six rule 31106 web-attack alerts from the Kali agent](../screenshots/wazuh_web_alerts.jpg)

**A triage note:** Wazuh's default ruleset flags all three under the same rule, **31106 "A web attack returned code 200 (success)"**, mapped to **T1190 Exploit Public-Facing Application**. It does not split SQL injection, XSS and traversal into separate signatures out of the box, so the analyst reads the URL in each alert to tell them apart. To fix that I wrote custom rules that split 31106 into SQLi / XSS / traversal at level 10 — see [custom-rules.md](custom-rules.md) to deploy and test them, and [triage-example.md](triage-example.md) for how I work one of these alerts.

To pull the raw records yourself on the manager:

```sh
sudo grep -iE 'sqli|xss_r|etc/passwd' /var/ossec/logs/alerts/alerts.json | tail
```

The dashboard view of the same alerts is under **Threat Hunting**, filtered to the Kali agent.

## Windows endpoint

The account-tampering commands (`net user labtest ... /add` then `/delete`) raised Windows Security events that the Windows agent (`001 / WIN11-VICTIM / 192.168.64.3`) forwarded from the Security channel, decoded by `windows_eventchannel`. The records are in [../evidence/wazuh-alerts.txt](../evidence/wazuh-alerts.txt).

| Windows event | Wazuh rule | Level | Description | ATT&CK |
|---|---|---|---|---|
| 4720 | 60109 | 8 | User account enabled or created | T1098 |
| 4726 | 60111 | 8 | User account disabled or deleted | T1098, T1531 |

![Wazuh: the 4720 and 4726 account events from the Windows agent](../screenshots/wazuh_windows_alerts.jpg)

Creating the user also produced 4722 (account enabled, rule 60109) and 4738 (account changed, rule 60110). So one `net user /add` is several Security events, which is itself worth knowing when you triage account activity.
