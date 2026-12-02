# Bulk Create Active Directory Users from a CSV File with PowerShell

New staff do not arrive one at a time. In this lab I used a PowerShell script to read a CSV file of 20 new starters and create their Active Directory accounts in one go. The script checks each row first, skips bad rows and people who already exist, and has a dry-run mode. I then synced the users to Microsoft Entra ID and checked them there.

## About this lab

This lab runs on the Windows Server 2025 domain controller from my [Hybrid Identity lab](../hybrid-identity-lab/). The people in the CSV are made-up test users. I designed the lab with help from an AI assistant (Claude), which also wrote the first version of the script. I ran it on my own server, tested it, hit the problems listed below and fixed them.

## Goal

Create many users safely and consistently, and be able to run the script twice without making duplicates.

## What the script does

- Reads a CSV with the columns `FirstName`, `Initials`, `LastName`, `Username`, `Email`, `StreetAddress`, `City`, `ZipCode`, `State`, `Country`, `Department`, `Password`, `JobTitle`, `Company` and `OU`
- Checks each row: a name and username are present, the email is valid, and the email domain matches my domain
- Skips a row with a problem and says why in the output
- Skips a user who already exists, so it is safe to run twice
- Creates the user in the OU from the CSV, and makes them change the password at first sign-in
- Has a dry-run mode (`-WhatIf`) that changes nothing
- Writes a log file, with no passwords in it

Files: [`NEW-BulkADUsers.ps1`](NEW-BulkADUsers.ps1), [`NEWUSERS_for_github.csv`](NEWUSERS_for_github.csv) (fixed) and [`NEWUSERS_with_errors.csv`](NEWUSERS_with_errors.csv) (the version with four bad emails, to show how the checks work). The password column is empty in both files. The script asks for a temporary password when it runs.

## Steps

### 1. The CSV
The CSV has 20 test users across seven departments (IT, Support, Sales, Finance, HR, Operations and Marketing). I first made it with four bad email addresses on purpose, to see if the script would catch them. This is the fixed version.

![The CSV in Excel](images/01-csv-in-excel.png)

### 2. Take a snapshot first
Before making changes I took a VirtualBox snapshot of the server called "before bulk users", so I could go back if something went wrong.

![VirtualBox snapshot](images/02-vm-snapshot.png)

### 3. Check the server is ready
The Active Directory PowerShell module is installed.

![Active Directory module](images/03-active-directory-module.png)

My domain is `davmauresources.com`.

![Domain details](images/04-domain-details.png)

The domain is also listed as a UPN suffix, which is the part after the `@` in a user's sign-in name. Using my verified custom domain means the users can sync to Entra ID.

![UPN suffix](images/05-upn-suffix.png)

### 4. Look at what is there now
Before the script, the domain had 14 accounts: the built-in accounts, the Entra Connect sync account, and users from my earlier labs.

![Users before the script](images/06-users-before.png)

### 5. Dry run
I ran the script with `-WhatIf` and typed a temporary password when it asked (it shows as stars).

```powershell
.\NEW-BulkADUsers.ps1 -CsvPath .\NEWUSERS_for_github.csv -WhatIf
```

![Dry run, start](images/07-dry-run-start.png)

The summary says `Created: 0 Skipped: 4 Failed: 0`. Sixteen rows say "WhatIf: dry run, nothing changed". The four skipped rows are the ones with bad emails (a missing `.com`, a misspelled domain, and two missing `@` signs). Nothing was created, which is what a dry run should do.

![Dry run summary](images/08-dry-run-summary.png)

### 6. First real run
I ran the same command without `-WhatIf`. Sixteen new users appeared in the `LabUsers` OU, with department, job title and email filled in. The four rows with bad emails were skipped again. I did not capture a screenshot of the output of this run, so this one shows the result. Later I found that these 16 accounts were created disabled (see step 10).

![Users after the first run](images/09-users-after-first-run.png)

The users show in Active Directory Users and Computers.

![LabUsers OU](images/10-aduc-labusers-ou.png)

### 7. Fix the CSV and run it again
I fixed the four emails in the CSV and ran the script again. The result was `Created: 4 Skipped: 16 Failed: 0`. The four fixed users were created, and the sixteen existing users were skipped with "User already exists". So the script did not make duplicates.

![Second run](images/11-second-run.png)

### 8. Sync to Microsoft Entra ID
I synced the changes with `Start-ADSyncSyncCycle -PolicyType Delta`. In the Entra admin centre I filtered the users to company name "Unknown", which is the company in my CSV. It shows **20 users**, and every one has "On-premises sync enabled" set to Yes.

![20 synced users in Entra ID](images/12-entra-20-synced-users.png)

### 9. Final check in Active Directory
A last `Get-ADUser` check shows all 20 users in the OU with the right department, job title and email.

![Final check](images/13-final-check-in-ad.png)

### 10. Check the accounts are enabled
I checked whether the new accounts were enabled:

```powershell
Get-ADUser -Filter * -SearchBase "OU=LabUsers,DC=davmauresources,DC=com" -Properties Enabled | Select-Object Name, Enabled | Format-Table
```

The 16 users from the first run showed `Enabled: False`. The four from the second run showed `True`. (Jane Doe was already disabled from an earlier lab.)

![16 accounts disabled](images/14-accounts-disabled.png)

I reset the password on those 16 accounts with a stronger temporary password, enabled them, and set them to change the password at first sign-in. I only selected disabled users with the company "Unknown", so my older users were not touched.

```powershell
$users = Get-ADUser -Filter {Company -eq "Unknown" -and Enabled -eq $false} -SearchBase $ou
$users | Set-ADAccountPassword -Reset -NewPassword $pw
$users | Enable-ADAccount
$users | Set-ADUser -ChangePasswordAtLogon $true
```

All of the lab users now show `True`.

![All lab users enabled](images/15-accounts-enabled-after-fix.png)

## Problems and fixes

| Problem | Cause | Fix |
|---|---|---|
| The first run created all 20 users and skipped nobody, even though four emails were bad | I had run an older version of the script that did not read the email and username columns | I deleted that OU and its users, then ran the correct script. The checks then worked as expected |
| The 16 users from the first real run were created **disabled** | Most likely the temporary password I typed did not meet the domain's password rules, and Windows left the new accounts behind, disabled. The second run, with a stronger password, created enabled accounts | I reset the password on those accounts, enabled them and made them change it at first sign-in. I also changed the script so that if a password is rejected, it removes the half-made account and reports `Failed` (I have not tested this change yet) |
| `Start-ADSyncSyncCycle` failed with `AADSTS700024: Client assertion is not within its valid time range` | The server's clock was behind after the virtual machine had been paused, so the sign-in token looked expired to Microsoft | I resynced the time (`w32tm /resync /force`), restarted the sync service and ran the sync again. It worked |

The second problem is the same kind of fault as the clock problem in my Hybrid Identity lab: a wrong server clock stops Entra Connect. After a virtual machine has been off or paused, I now check the clock first.

## What I learned

- A dry run with `-WhatIf` is a safe way to see what a script will do before it changes anything.
- A script should check its input. Four bad emails were caught before any account was created for them.
- Checking whether a user already exists means the script can be run twice without making duplicates.
- Always check that I am running the right version of a script. The first mix-up cost me a cleanup.
- "Created" is not the same as "working". After a bulk run I should check the `Enabled` state of the accounts, not only that they exist.
- A wrong clock on the server can break the sync to Entra ID, and the error message names the time range.

## Not covered

I did not sign in as one of the new users to test the forced password change. I did not test what happens with a password that fails the domain's rules. I did not create department groups, assign licences or create mailboxes. I did not delete the test users, so I can use them in later labs.

## Skills shown

PowerShell, Active Directory, OUs, CSV import, input checks, dry runs with `-WhatIf`, Microsoft Entra Connect sync, troubleshooting and documentation.
