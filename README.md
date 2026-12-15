# SOC Homelab: Wazuh SIEM, Windows 11 and Kali

![SIEM](https://img.shields.io/badge/SIEM-Wazuh%204.14-005792)
![Endpoint](https://img.shields.io/badge/Endpoint-Windows%2011%20%2B%20Sysmon-0078D6)
![Attacker](https://img.shields.io/badge/Attacker-Kali%20Linux-557C94)
![Framework](https://img.shields.io/badge/Mapped%20to-MITRE%20ATT%26CK-C0392B)
![Platform](https://img.shields.io/badge/Virtualization-UTM%20%2F%20QEMU-333333)

A home security operations lab where I attack a target, collect the logs, and work the alerts the way a SOC analyst does. I built it to learn the blue-team loop end to end: **set up the SIEM, onboard log sources, run real attacks, and confirm the SIEM ingests and flags them.**

Everything runs in three virtual machines on an isolated `192.168.64.0/24` network, so nothing in the lab touches a real network.

> Built by **Jose Alfonso Luis S. Jimenez**. Google Cybersecurity Professional Certificate; CompTIA Security+ in progress. I am moving into a SOC analyst role, and this is the project I point to.

## Contents

- [Lab layout](#lab-layout)
- [What I set up](#what-i-set-up)
- [Attacks I ran](#attacks-i-ran)
- [What reaches the SIEM](#what-reaches-the-siem)
- [MITRE ATT&CK mapping](#mitre-attck-mapping)
- [Custom rules and triage](#custom-rules-and-triage)
- [Problems I hit and how I fixed them](#problems-i-hit-and-how-i-fixed-them)
- [Reproduce it](#reproduce-it)
- [What this project shows](#what-this-project-shows)
- [How this was built](#how-this-was-built)
- [Repo contents](#repo-contents)

## Lab layout

```mermaid
flowchart LR
    K["Kali Linux 192.168.64.4<br/>attacker + Wazuh agent"] -- "SQLi, XSS,<br/>path traversal" --> D["DVWA<br/>(Docker on Kali)"]
    K -- "nmap host discovery" --> NET(["lab subnet<br/>192.168.64.0/24"])
    D -- "access log" --> K
    K -- "web-attack logs<br/>over TCP 1514" --> S["Wazuh 4.14 SIEM<br/>Ubuntu 24.04, 192.168.64.2"]
    W["Windows 11 192.168.64.3<br/>Wazuh agent + Sysmon"] -- "Security + Sysmon<br/>over TCP 1514" --> S
```

| Machine | OS | IP | Role |
|---|---|---|---|
| **Wazuh SIEM** | Ubuntu Server 24.04 | 192.168.64.2 | Wazuh 4.14 all-in-one: manager, indexer and dashboard |
| **Endpoint** | Windows 11 (ARM) | 192.168.64.3 | Monitored host with the Wazuh agent and Sysmon |
| **Attacker** | Kali Linux | 192.168.64.4 | Runs the attacks and hosts DVWA in Docker; its web log is also a monitored source |

![The three VMs in UTM](screenshots/utm_lab.jpg)

## What I set up

- Installed **Wazuh 4.14 all-in-one** (manager, indexer, dashboard) on Ubuntu Server from the command line.
- Enrolled **Wazuh agents** on the Windows 11 endpoint and on Kali. Enrollment uses TCP 1515, agent traffic uses TCP 1514.
- Installed **Sysmon** on Windows with the [SwiftOnSecurity config](https://github.com/SwiftOnSecurity/sysmon-config) and added the `Microsoft-Windows-Sysmon/Operational` channel to the Windows agent, next to the Security, System and Application logs.
- Ran **DVWA** (Damn Vulnerable Web Application) in Docker on Kali as a deliberately vulnerable target, published on port 80, with its Apache log bind-mounted to `/opt/dvwa-logs` on the Kali host.
- Onboarded the DVWA web server's **access log as a new log source**: pointed the Kali agent's `localfile` config at `/opt/dvwa-logs/access.log` ([config](configs/kali-agent-localfile.xml)), so every request to DVWA is forwarded to the manager.

![Kali agent log: the top error is enrollment failing on 1515 while the manager was down; after a restart the agent gets a valid key (1515) and connects to the manager on 1514](screenshots/agent_connected.jpg)

*Reading the log: the first line is the agent failing to reach the enrollment service on **1515** (the manager VM was suspended — see [troubleshooting](docs/troubleshooting.md)). After a restart it gets `Valid key received` on 1515, then `Connected to the server … 1514/tcp` — enrollment on 1515, log shipping on 1514.*

## Attacks I ran

All from the Kali box, against machines I own, authenticated to DVWA at security level **Low**. The exact commands and real output are in [docs/attacks.md](docs/attacks.md) and [evidence/attack-output.txt](evidence/attack-output.txt).

| # | Attack | Tool | Result |
|---|---|---|---|
| 1 | **SQL injection (UNION)** | curl and browser | Dumped all five DVWA users and their MD5 password hashes |
| 2 | **Reflected XSS** | curl | `<script>` payload echoed back into the page unescaped |
| 3 | **Path traversal / LFI** | curl | Read `/etc/passwd` through `../../../../../../etc/passwd` |
| 4 | **Recon** | nmap | Host discovery across `192.168.64.0/24` |
| 5 | **Account tampering** | Windows CLI | Create and delete a local user; the SIEM alerted on both (4720 → rule 60109, 4726 → rule 60111) |

The SQL injection returned the credential table:

```
admin    5f4dcc3b5aa765d61d8327deb882cf99   (password)
gordonb  e99a18c428cb38d5f260853678922e03   (abc123)
1337     8d3533d75ae2c3966d7e0d4fcc69216b   (charley)
pablo    0d107d09f5bbe40cade3de5c71e9e9b7   (letmein)
smithy   5f4dcc3b5aa765d61d8327deb882cf99   (password)
```

![SQL injection dumping DVWA's user table and password hashes](screenshots/dvwa_breach.jpg)

## What reaches the SIEM

Every request against DVWA is written to the Apache access log, and the Wazuh agent on Kali forwards that log to the manager over TCP 1514. I checked that the agent reads the whole file: its logcollector offset equals the file size, so no attack line is missed.

The forwarded attack requests are in [evidence/access-log-attacks.log](evidence/access-log-attacks.log). Decoded, they read:

```
"GET /vulnerabilities/sqli/?id=1' UNION SELECT user, password FROM users-- -&Submit=Submit"
"GET /vulnerabilities/xss_r/?name=<script>alert(document.cookie)</script>"
"GET /vulnerabilities/fi/?page=../../../../../../etc/passwd"
```

All three attacks raised alerts on the manager. The raw records are in [evidence/wazuh-alerts.txt](evidence/wazuh-alerts.txt). Wazuh's default ruleset flagged each one under **rule 31106 "A web attack returned code 200 (success)"**, level 6, mapped to **MITRE T1190 (Exploit Public-Facing Application)**, tagged to the Kali agent. The default ruleset does not split SQLi / XSS / traversal into separate signatures, so to tell them apart I read the URL in each alert. More on that in [docs/detection.md](docs/detection.md).

So I wrote **custom rules** ([rules/local_rules.xml](rules/local_rules.xml)) that sit on top of 31106 and split it into SQL injection (100310), XSS (100311) and path traversal (100312) at level 10, so the attack type shows in the alert. How to deploy and test them with `wazuh-logtest` is in [docs/custom-rules.md](docs/custom-rules.md). For how I read one of these alerts end to end — what I check, my verdict, and what I would do next — see [docs/triage-example.md](docs/triage-example.md).

![Wazuh Threat Hunting: the web attacks under rule 31106 from the Kali agent](screenshots/wazuh_web_alerts.jpg)

## MITRE ATT&CK mapping

| Tactic | Technique | Lab activity | Alert in SIEM |
|---|---|---|---|
| Reconnaissance | Active Scanning (T1595) | nmap host discovery | not alerted |
| Initial Access | Exploit Public-Facing Application (T1190) | SQLi, XSS, path traversal vs DVWA | rule 31106 |
| Credential Access | Unsecured Credentials (T1552) | Password hashes dumped from the users table | my own mapping; seen only as the SQLi alert |
| Persistence | Account Manipulation (T1098) | Local user created on Windows (4720) | rule 60109 |
| Impact | Account Access Removal (T1531) | Local user deleted on Windows (4726) | rule 60111 |

Note: Wazuh's default rules map the Windows account events to **T1098 (Account Manipulation)**, and the delete to **T1098 + T1531**. That is what the SIEM actually fired, so that is what I report, rather than the technique I might have picked by hand.

## Custom rules and triage

The default ruleset tells me *that* a web attack happened, not *which*. I wrote three rules in [rules/local_rules.xml](rules/local_rules.xml) that split the generic web-attack rule (31106) into:

- **100310** — SQL injection (`UNION SELECT`, `' OR '1'='1`)
- **100311** — reflected XSS (`<script>`, `onerror=`)
- **100312** — path traversal / LFI (`../`, `etc/passwd`)

Each raises the level to 10 and carries the attack type in the alert. [docs/custom-rules.md](docs/custom-rules.md) shows how to deploy them and verify each one with `wazuh-logtest` (no re-attack needed). [docs/triage-example.md](docs/triage-example.md) is a full triage write-up of the SQL-injection alert: what I see, what I check, my verdict, and what I would do next on a production system.

## Problems I hit and how I fixed them

The full list is in [docs/troubleshooting.md](docs/troubleshooting.md). The ones that taught me the most:

- **My attacks logged in as 302 redirects and detected nothing.** My first runs hit DVWA without a valid session, so every request bounced to the login page (HTTP 302) and never reached the vulnerable code. The fix: carry the DVWA session and `user_token` through the login POST, set the security cookie, then attack. Once authenticated, the requests returned 200 and the payloads worked.
- **The DVWA container would not restart.** Its entrypoint deletes its own database seed file after the first run, so `docker start` fails every time after the first. I now recreate it from the image each time with [scripts/dvwa-up.sh](scripts/dvwa-up.sh).
- **Path traversal needed six `../`, not four.** `../../../../etc/passwd` returned the page shell with no file; `../../../../../../etc/passwd` (or the absolute `/etc/passwd`) returned the real file.
- **The DVWA log source was configured twice.** The Kali agent had two identical `localfile` blocks for the access log, so every web event was sent and alerted twice. I removed the duplicate and restarted the agent.
- **Sysmon was installed but never forwarded.** Sysmon was running on Windows, but the agent's config only listed the Application, Security and System logs. I added the Sysmon channel and restarted the agent.
- **Agent enrollment failed with "Unable to connect to enrollment service :1515".** The Wazuh VM had been suspended when the Mac slept, so nothing was listening. I now confirm the manager is up before touching the agent.

## Reproduce it

```bash
# On Kali: bring DVWA up (recreates the container, publishes port 80, mounts the log)
scripts/dvwa-up.sh

# Run the authenticated attacks and print the output
scripts/run-attacks.sh
```

## What this project shows

- **SIEM operations:** standing up Wazuh end to end, not just reading a dashboard someone else built.
- **Log-source onboarding:** the day-one SOC task of getting a new source into the SIEM and confirming every line arrives.
- **Endpoint telemetry:** Windows Security events alerting in the SIEM, and Sysmon forwarded for process-level detail.
- **Attack knowledge:** running the attacks myself, debugging them until they actually worked, so I know what the alerts represent.
- **Detection and triage:** tracing an attack from the payload to the forwarded log to the alert, and mapping it to ATT&CK.

## How this was built

I built and ran this lab myself: installing Wazuh, enrolling the agents, running the
attacks, debugging them until they worked (the 302 fix was mine), onboarding the log
sources, and writing the custom rules and the triage note. The alert IDs, levels and
log lines here are copied from my own running lab.

I used Claude (an AI assistant) as a pair-programmer while writing this up — to
organise the documentation, draft wording, and sanity-check the rule syntax. Every
technical claim was produced by, and checked against, the actual lab. I can walk
through any file or command in this repo.

## Repo contents

```
soc-homelab/
├── README.md                      this page
├── docs/
│   ├── attacks.md                 step-by-step attacks and payloads
│   ├── detection.md               the SIEM side: rules and the alerts raised
│   ├── custom-rules.md            the rules I wrote, and how to test them
│   ├── triage-example.md          a full triage write-up of one alert
│   └── troubleshooting.md         problems I hit and the fixes
├── rules/
│   └── local_rules.xml            custom Wazuh rules (SQLi / XSS / traversal)
├── configs/
│   └── kali-agent-localfile.xml   the log-source config
├── scripts/
│   ├── dvwa-up.sh                 recreate the DVWA container
│   └── run-attacks.sh             authenticated attack run
├── evidence/
│   ├── attack-output.txt          attack output from Kali
│   ├── access-log-attacks.log     the forwarded attack log lines
│   └── wazuh-alerts.txt           the alerts Wazuh raised
└── screenshots/                   lab and attack evidence
```

## What's next

- More custom rules, and tuning out the noise an open DVWA generates.
- A port scan of the Windows endpoint with the VM up, to add that to the evidence.
- As a separate project, an AI triage layer that summarises a Wazuh alert and maps it to ATT&CK, with any IP block held for human approval. It is a work in progress and is not part of this repo yet; I will link it here when it is ready.
