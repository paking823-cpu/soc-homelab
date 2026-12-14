#!/bin/sh
# Run this ON THE WAZUH MANAGER (192.168.64.2) to pull the real alerts the
# forwarded DVWA attacks produced. Paste the output back.
#   sudo sh wazuh-evidence.sh
AL=/var/ossec/logs/alerts/alerts.json
echo "# Wazuh alerts for the DVWA web attacks, newest last"
grep -h -E 'vulnerabilities/(sqli|xss_r|fi)|UNION SELECT|etc/passwd' "$AL" 2>/dev/null | tail -40 | \
python3 -c '
import sys, json
for line in sys.stdin:
    try: a = json.loads(line)
    except Exception: continue
    r = a.get("rule", {})
    mitre = ",".join(r.get("mitre", {}).get("id", []))
    url = a.get("data", {}).get("url", "")
    print(f'"'"'level {r.get("level"):>2}  rule {r.get("id"):>6}  {r.get("description","")[:55]:<55}  {mitre}  {url[:40]}'"'"')
'
