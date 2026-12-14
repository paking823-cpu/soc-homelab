# Custom detection rules

Out of the box, Wazuh flags the three web attacks in this lab under one rule,
**31106 "A web attack returned code 200 (success)"**. That is a start, but at a
real console you want the alert to say *which* attack it was. These rules do that.

## What they add

[../rules/local_rules.xml](../rules/local_rules.xml) adds three child rules on top of
31106. Each matches the attack signature in the request URL and raises the level from
6 to 10, so the attack type is in the alert instead of only in the raw URL.

| Rule | Fires on | Example signature | Level | ATT&CK |
|---|---|---|---|---|
| 100310 | SQL injection | `UNION SELECT`, `' OR '1'='1` | 10 | T1190 |
| 100311 | Reflected XSS | `<script>`, `onerror=` | 10 | T1190 |
| 100312 | Path traversal / LFI | `../`, `etc/passwd` | 10 | T1190, T1083 |

## Deploy (on the manager)

```sh
sudo cp rules/local_rules.xml /var/ossec/etc/rules/local_rules.xml
sudo systemctl restart wazuh-manager
```

## Test without attacking again

`wazuh-logtest` runs a single log line through the ruleset and shows which rule
fires, so you can prove the rules work without touching DVWA. Run it on the manager,
paste one access-log line, press Enter:

```sh
sudo /var/ossec/bin/wazuh-logtest
```

Paste each of these (the real attack lines from the lab):

```
172.17.0.1 - - [14/Dec/2026:12:45:20 +0000] "GET /vulnerabilities/sqli/?id=1%27+UNION+SELECT+user%2C+password+FROM+users--+-&Submit=Submit HTTP/1.1" 200 5284 "-" "SOClab-curl"
172.17.0.1 - - [14/Dec/2026:12:45:20 +0000] "GET /vulnerabilities/xss_r/?name=%3Cscript%3Ealert%28document.cookie%29%3C%2Fscript%3E HTTP/1.1" 200 4675 "-" "SOClab-curl"
172.17.0.1 - - [14/Dec/2026:12:45:20 +0000] "GET /vulnerabilities/fi/?page=../../../../../../etc/passwd HTTP/1.1" 200 4523 "-" "SOClab-curl"
```

Each should now resolve to rule **100310**, **100311** and **100312** respectively,
at level 10, instead of the generic 31106.
