# SOC Homelab: Wazuh SIEM, Windows 11 and Kali

![SIEM](https://img.shields.io/badge/SIEM-Wazuh%204.14-005792)
![Endpoint](https://img.shields.io/badge/Endpoint-Windows%2011%20%2B%20Sysmon-0078D6)
![Attacker](https://img.shields.io/badge/Attacker-Kali%20Linux-557C94)
![Framework](https://img.shields.io/badge/Mapped%20to-MITRE%20ATT%26CK-C0392B)
![Platform](https://img.shields.io/badge/Virtualization-UTM%20%2F%20QEMU-333333)

A home security operations lab where I attack a target, collect the logs, and work the alerts the way a SOC analyst does. I built it to learn the blue-team loop end to end: **set up the SIEM, onboard log sources, run real attacks, and confirm the SIEM catches them.**

Everything runs in three virtual machines on an isolated `192.168.64.0/24` network, so nothing in the lab touches a real network.

> Built by **Jose Alfonso Luis S. Jimenez**. Google Cybersecurity Professional Certificate; CompTIA Security+ in progress. I'm moving into a SOC analyst role, and this is the project I point to.

## Contents

- [Lab layout](#lab-layout)
- [What I set up](#what-i-set-up)
- [Attacks I ran](#attacks-i-ran)
- [What the SIEM caught](#what-the-siem-caught)
- [MITRE ATT&CK mapping](#mitre-attck-mapping)
- [Problems I hit and how I fixed them](#problems-i-hit-and-how-i-fixed-them)
- [What this project shows](#what-this-project-shows)
- [Repo contents](#repo-contents)

## Lab layout

```mermaid
flowchart LR
    K["Kali Linux 192.168.64.4<br/>attacker + Wazuh agent"] -- "SQLi, XSS,<br/>path traversal" --> D["DVWA<br/>(Docker on Kali)"]
    K -- "nmap scan" --> W["Windows 11 192.168.64.3<br/>Wazuh agent + Sysmon"]
    D -- "access log" --> K
    K -- "logs over TCP 1514" --> S["Wazuh 4.14 SIEM<br/>Ubuntu 24.04, 192.168.64.2"]
    W -- "logs over TCP 1514" --> S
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
- Installed **Sysmon** on Windows with the [SwiftOnSecurity config](https://github.com/SwiftOnSecurity/sysmon-config) and forwarded the Sysmon channel into Wazuh, so process creation and network connections show up in the SIEM.
- Ran **DVWA** (Damn Vulnerable Web Application) in Docker on Kali as a deliberately vulnerable target.
- Onboarded the DVWA web server's **access log as a new log source**: exposed the container's log to the Kali host, then pointed the agent's `localfile` config at it ([config](configs/kali-agent-localfile.xml)).

![Agent enrollment: valid key received, then connected to the manager on 1514](screenshots/agent_connected.jpg)

## Attacks I ran

All from the Kali box, against machines I own. Full commands are in [docs/attacks.md](docs/attacks.md). DVWA security level: **Low**.

| # | Attack | Tool | What it did |
|---|---|---|---|
| 1 | **Recon** | nmap | Host discovery across the subnet, then a full TCP port scan of Windows (65,534 ports filtered by the firewall) |
| 2 | **SQL injection** | manual (DVWA) | UNION-based injection that dumped the users table and password hashes |
| 3 | **Reflected XSS** | manual (DVWA) | Injected `<script>` payloads |
| 4 | **Path traversal** | manual (DVWA) | `../../../../etc/passwd` requests |
| 5 | **Account tampering** | Windows CLI | Created and deleted a local user (events 4720 / 4726) |

![SQL injection dumping DVWA's user table and password hashes](screenshots/dvwa_breach.jpg)

## What the SIEM caught

Every request against DVWA went into the web server's access log, and the Wazuh agent on Kali forwarded that log to the manager. The payloads reached Wazuh, and its web-attack rules raised alerts for them in the dashboard.

| Attack | Signature in the log | Detected as |
|---|---|---|
| SQL injection | `UNION SELECT`, `' OR '1'='1` | SQL injection / web attack |
| Reflected XSS | `<script>` | Cross-site scripting |
| Path traversal | `../../../../etc/passwd` | Directory traversal |
| nmap scan | burst of requests | Scanning / recon |

![The attack requests in the forwarded access log](screenshots/attack_log.jpg)

<!-- TODO: add screenshots/wazuh_alerts.png (alerts in Threat Hunting, filtered to the Kali agent) and screenshots/wazuh_agents.png (the agent list) -->

## MITRE ATT&CK mapping

| Tactic | Technique | Lab activity |
|---|---|---|
| Reconnaissance | Active Scanning (T1595) | nmap host discovery and port scan |
| Initial Access | Exploit Public-Facing Application (T1190) | SQL injection, XSS and path traversal against DVWA |
| Credential Access | Unsecured Credentials (T1552) | Password hashes dumped from the users table |
| Persistence | Create Account: Local Account (T1136.001) | Local user created on Windows (event 4720) |
| Impact | Account Access Removal (T1531) | Local user deleted on Windows (event 4726) |

## Problems I hit and how I fixed them

The full list is in [docs/troubleshooting.md](docs/troubleshooting.md). The two that taught me the most:

- **Agent enrollment failed with "Unable to connect to enrollment service :1515".** The config was fine. The Wazuh VM had been suspended when the Mac went to sleep, so nothing was listening. Resuming the VM fixed it. I now confirm the manager is up before touching the agent config.
- **SQL injection returned a 500 error.** MySQL's `-- ` comment needs a trailing space, and the form stripped it. Ending the payload with `#` worked.

## What this project shows

- **SIEM operations:** standing up Wazuh end to end, not just reading a dashboard someone else built.
- **Log-source onboarding:** the day-one SOC task of getting a new source into the SIEM and confirming it arrives.
- **Endpoint telemetry:** Sysmon on Windows for process- and network-level visibility.
- **Attack knowledge:** running the attacks myself, so I know what the alerts actually represent.
- **Detection and triage:** tracing an attack from the payload to the alert, and mapping it to ATT&CK.

## Repo contents

```
soc-homelab/
├── README.md                      this page
├── docs/
│   ├── attacks.md                 step-by-step attacks and payloads
│   └── troubleshooting.md         problems I hit and the fixes
├── configs/
│   └── kali-agent-localfile.xml   the log-source config
└── screenshots/                   lab and attack evidence
```

## What's next

I'm building an AI triage layer on top of this lab. Wazuh alerts get a plain-English summary and an ATT&CK mapping from the Claude API, and any IP block waits for my approval in Telegram.
