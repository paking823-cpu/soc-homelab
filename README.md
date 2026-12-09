# SOC Homelab: Wazuh SIEM, Windows 11 and Kali

A three-VM security operations lab I built on a MacBook Air (Apple Silicon) to practice the full loop a SOC analyst works in: attack a target, collect the logs, and see what the SIEM catches.

Everything runs in UTM (QEMU) on an isolated `192.168.64.0/24` network, so nothing in the lab touches a real network.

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
| Wazuh SIEM | Ubuntu Server 24.04 | 192.168.64.2 | Wazuh 4.14 all-in-one: manager, indexer and dashboard |
| Endpoint | Windows 11 (ARM) | 192.168.64.3 | Monitored host with the Wazuh agent and Sysmon |
| Attacker | Kali Linux | 192.168.64.4 | Runs the attacks and hosts DVWA in Docker; its web log is also a monitored source |

![The three VMs in UTM](screenshots/utm_lab.jpg)

## What I set up

- Installed Wazuh 4.14 all-in-one on Ubuntu Server from the command line.
- Enrolled Wazuh agents on the Windows 11 endpoint and on Kali. Enrollment uses TCP 1515 and agent traffic uses TCP 1514.
- Installed Sysmon on Windows with the [SwiftOnSecurity config](https://github.com/SwiftOnSecurity/sysmon-config) and forwarded the Sysmon event channel into Wazuh, so process creation and network connections show up in the SIEM.
- Ran DVWA (Damn Vulnerable Web Application) in Docker on Kali as a deliberately vulnerable target.
- Added the DVWA web server's access log as a new log source: exposed the container's log to the Kali host, then pointed the agent's `localfile` config at it ([config](configs/kali-agent-localfile.xml)).

![Agent enrollment: valid key received, then connected to the manager on 1514](screenshots/agent_connected.jpg)

## Attacks I ran

All from the Kali box, against machines in the lab. Step-by-step commands are in [docs/attacks.md](docs/attacks.md).

1. **Recon.** nmap host discovery across the subnet, then a full TCP port scan of the Windows endpoint. The Windows firewall filtered 65,534 of 65,535 ports, which is a finding in its own right.
2. **SQL injection.** A UNION-based injection against DVWA's user lookup returned the whole users table with password hashes, where the page should have shown one record.
3. **Reflected XSS and path traversal.** Script payloads and `../../../../etc/passwd` requests, to generate more web-attack signatures.
4. **Account changes on Windows.** Created and then deleted a local user to generate account-management events 4720 (created) and 4726 (deleted).

![SQL injection dumping DVWA's user table and password hashes](screenshots/dvwa_breach.jpg)

## What the SIEM saw

Every request against DVWA went into the web server's access log, and the Wazuh agent on Kali forwarded that log to the manager. The payloads (`UNION SELECT`, `' OR '1'='1`, `<script>` and the traversal string) reached Wazuh, and its web-attack rules raised alerts for them in the dashboard.

![The attack requests in the forwarded access log](screenshots/attack_log.jpg)

<!-- TODO: add screenshots/wazuh_alerts.png, the alerts in Threat Hunting filtered to the Kali agent -->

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

- **Agent enrollment failed with "Unable to connect to enrollment service :1515".** The config was fine. The Wazuh VM had been suspended when the Mac went to sleep, so nothing was listening. Resuming the VM fixed it. I now check that the manager is up before I touch the agent config.
- **SQL injection returned a 500 error.** MySQL's `-- ` comment needs a trailing space, and the form was stripping it. Ending the payload with `#` instead worked.

## Tools

UTM (QEMU), Wazuh 4.14, Sysmon, Ubuntu Server 24.04, Windows 11, Kali Linux, Docker, DVWA, nmap, curl.

## Next

I'm building an AI triage layer on top of this lab. Wazuh alerts get a plain-English summary and an ATT&CK mapping from the Claude API, and any IP block waits for my approval in Telegram.

---

Built by Jose Alfonso Luis S. Jimenez. Google Cybersecurity Professional Certificate; CompTIA Security+ in progress.
