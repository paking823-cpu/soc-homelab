# Triage example: a SQL injection alert

A worked example of how I read one alert from this lab end to end, the way I would
on a shift. The alert is real (from [../evidence/wazuh-alerts.txt](../evidence/wazuh-alerts.txt));
the commentary is mine.

## The alert

```
Rule:    31106  "A web attack returned code 200 (success)"   (level 6)
Agent:   002 / KALI-ATTACKER / 192.168.64.4
Time:    2026-12-14 12:45:20 UTC
URL:     /vulnerabilities/sqli/?id=1' UNION SELECT user, password FROM users-- -
Decoder: web-accesslog     Source log: /opt/dvwa-logs/access.log
```

## What I see

- The query string carries `UNION SELECT user, password FROM users-- -`. That is a
  textbook **UNION-based SQL injection**, not a scanner guess: it names real columns
  (`user`, `password`) and a real table (`users`), with `-- -` to comment out the
  rest of the query.
- The response code is **200**, so the app answered the injected query instead of
  erroring. The request reached vulnerable code.
- The target path is DVWA's `sqli` page, a known-vulnerable app.

## What I checked

1. **Same source, other requests.** I pivoted on the agent and source IP and found
   XSS (`xss_r`) and path-traversal (`fi/?page=../../../../../../etc/passwd`) requests
   in the same second. One source running three different web attacks back to back.
2. **Response sizes.** The SQLi response is 5284 bytes against ~4500 for the others,
   consistent with extra rows (the dumped credential table) coming back.
3. **Scope.** Source `172.17.0.1` is the Docker gateway on the Kali host, and the
   agent is the Kali attacker box. This is the lab attacker, not an outside host.

## Verdict

**True positive, successful SQL injection.** In this lab it is expected activity, so
I would resolve it as a lab exercise. On a production app the same alert is a
**confirmed compromise of the database**: assume the `users` table (and its password
hashes) is exposed.

## What I would do next (production version)

- Escalate as a confirmed data-exposure incident; capture the full request and
  response.
- Block the source IP at the WAF/edge and preserve the web and DB logs.
- Hand to the app owner to patch the injection (parameterised queries) and to force a
  password reset for every account in that table, since the hashes are out.
- Hunt for the same `UNION SELECT` pattern from other sources over the last 30 days.

## What would change my mind

If the 200 response had been a fixed error page, or the body size matched a normal
one-row lookup, I would downgrade it to an *attempt* rather than a successful dump,
and check the DB logs to confirm whether the query ran.
