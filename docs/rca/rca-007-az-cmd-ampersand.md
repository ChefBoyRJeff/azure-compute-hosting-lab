# RCA-007: az cut arguments at the first "&", breaking a backup and two queries

Milestone: AZ-104 gap session · Date: 12-11-2026 (times Eastern) · Evidence: `gaps-02-webapp-backup.txt`; the failed queries are in the monitoring and backup repos' `gaps-01` files

## Summary
The first test run of the gap session had three failures that looked unrelated: the App Service backup failed with `Storage access failed ... (409) Conflict`, and two `az rest` queries (fired alerts, and Azure Backup alerts) came back with an empty `value: []`. All three passed a value containing `&` to `az`: a SAS URL and two REST URLs with query strings. On Windows, `az` is `az.cmd`, a batch file, and `cmd.exe` treats `&` as a command separator, so each value was cut at its first `&`. Passing the values from files (`--container-url @file`, `--url @file`) fixed all three on the rerun.

## Impact
No outage. A failed backup record (id 17) on the test app and about an hour lost to the rerun (11:46 AM -> 12:56 PM).

## Timeline
| Time (ET) | Event |
|---|---|
| 11:44 to 11:46 AM | Alert test: `az rest` for fired alerts prints `value: []` and exits with an error |
| 11:46 AM | The backup alert query does the same. `az webapp config backup create` prints backup 17 and exits with an error; backup 17 then fails with the 409 |
| 11:46 AM -> 12:56 PM | Compared the three failures: each had a `&` in one argument. Rewrote the script to put those values in files |
| 12:56 PM | Rerun: both queries return the alerts; backup 18 succeeds in 22 s |

## Root cause
`az.cmd` runs through `cmd.exe`. When PowerShell passes an argument with no spaces, it doesn't quote it, and `cmd.exe` then splits the command line at `&`. For the SAS URL, App Service got the container URL with only the first SAS parameter and no signature, so the storage call failed. For the REST URLs, the filters after the first `&` were dropped, so the query asked for something else and found nothing.

My explanation for the odd exit codes (not proven): each call printed a normal-looking result and still failed, because `cmd.exe` then tried to run the text after the `&` as a second command.

Confirmed: all three worked when the same values were passed from files. Not confirmed: why a SAS without a signature produced a 409 rather than a 403.

## Remediation
Wrote each value to a temporary file and passed `@<file>`, which `az` reads as the argument's value. Deleted the files after the call.

## Findings
1. An empty result isn't proof there's nothing to find. Two of the three failures looked like "no alerts yet" until I compared them.
2. This is the same class of problem as the edge platform's receiver scripts, where `cmd.exe` broke on parentheses in a JMESPath query.

## Prevention
- Any `az` value that holds a URL, SAS or query string goes through `@file` on Windows.
- Scripts check that a read returns what they expect before treating "empty" as a result.
