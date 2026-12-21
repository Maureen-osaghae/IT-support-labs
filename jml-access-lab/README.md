# Joiner, Mover, Leaver and Roles (Active Directory + Microsoft Entra ID)

I looked after the access of two made-up people from start to finish. **Tola Bello** joined the Sales team, then moved to Finance. **Ken Obi** left the company. Then I gave a new help desk user, **Hana Lee**, only the role she needs, and tested what she can and cannot do. Finally I caused and fixed three help desk tickets with a fourth made-up user, **Ada Eze**.

**What this shows:** user accounts, OUs, security groups, shared folder permissions, syncing to Microsoft Entra ID, moving and disabling accounts, and giving a help desk role with the least access needed.

## Environment

| Item | Detail |
|---|---|
| Domain | davmauresources.com, on a Windows Server 2025 domain controller (`WINDOWSERVER01`) |
| Cloud | Microsoft Entra ID, synced with Entra Connect Sync |
| Client | Windows 11 virtual machine, joined to the domain |
| Date | 14 to 21 December 2026 |

## The plan I made first

| Department | OU | Group | Shared folder |
|---|---|---|---|
| Sales (I named it "Sales administrator") | Sales administrator | SG-Sales administrator | \\WINDOWSERVER01\Sales administrator |
| Finance | Finance department | SG-Finance | \\WINDOWSERVER01\Finance |
| IT | IT | SG-IT | \\WINDOWSERVER01\IT |

| Stage | What I do |
|---|---|
| Joiner | Create the account in the department OU, add to the department group, check they can open their folder |
| Mover | Change department, move to the new OU, remove the old group, add the new group, check the old access is gone |
| Leaver | Disable the account, reset the password, remove from groups, move to a Disabled Users OU |

## Part 1: Setting up

I started with two OUs that already existed from earlier labs (`LabUsers` and `Finance department`).

![Starting OUs](images/01-starting-ous.png)

I created three new OUs: Sales administrator, IT and Disabled Users.

```powershell
$base = "OU=LabUsers,DC=davmauresources,DC=com"
foreach ($o in "Sales administrator","IT","Disabled Users") {
  New-ADOrganizationalUnit -Name $o -Path $base
}
```

![New OUs created](images/02-new-ous-created.png)
![OUs in Active Directory Users and Computers](images/06-ous-in-aduc.png)

Then I created the three shared folders. The share lets everyone in, and the folder permissions (NTFS) decide who can really open each one. Only the matching group, administrators and SYSTEM get access.

```powershell
foreach ($d in "Sales administrator","Finance","IT") {
  New-Item -ItemType Directory -Path "C:\Shares\$d" -Force | Out-Null
  New-SmbShare -Name $d -Path "C:\Shares\$d" -FullAccess "Authenticated Users"
  icacls "C:\Shares\$d" /inheritance:r /grant "BUILTIN\Administrators:(OI)(CI)F" "NT AUTHORITY\SYSTEM:(OI)(CI)F" "DAVMAURESOURCES\SG-${d}:(OI)(CI)M"
}
```

![Shared folders created](images/03-shared-folders-created.png)

I created Ken Obi, an existing Sales person, put him in the Sales group, and synced to Entra ID.

```powershell
New-ADUser -Name "Ken Obi" -GivenName Ken -Surname Obi -SamAccountName kobi -UserPrincipalName kobi@davmauresources.com -Department "Sales administrator" -Path "OU=Sales administrator,$base" -AccountPassword (Read-Host -AsSecureString "Password") -Enabled $true
Add-ADGroupMember -Identity "SG-Sales administrator" -Members kobi
Start-ADSyncSyncCycle -PolicyType Delta
```

![Ken created](images/04-ken-created-in-sales.png)
![Ken synced](images/05-ken-synced.png)
![Ken in Entra ID](images/07-ken-in-entra.png)

The three groups also appeared in Entra ID:

![Groups synced to Entra](images/16-groups-synced-to-entra.png)

## Part 2: Joiner. Tola Bello starts in Sales

**Ticket:** "New starter Tola Bello, Sales, starts today. Needs an account and the Sales folder."

```powershell
New-ADUser -Name "Tola Bello" -GivenName Tola -Surname Bello -SamAccountName tbello -UserPrincipalName tbello@davmauresources.com -Department "Sales administrator" -Path "OU=Sales administrator,$base" -AccountPassword (Read-Host -AsSecureString "Password") -ChangePasswordAtLogon $true -Enabled $true
Add-ADGroupMember -Identity "SG-Sales administrator" -Members tbello
Get-ADPrincipalGroupMembership tbello | Select Name
Start-ADSyncSyncCycle -PolicyType Delta
```

![Tola created](images/08-tola-created.png)
![Tola's groups before the move](images/09-tola-groups-before.png)
![Tola in Entra ID](images/10-tola-in-entra.png)

On the Windows 11 machine, Tola had to change her password at first sign-in, because I set the account that way.

![Password must be changed](images/11-tola-must-change-password.png)
![Password changed](images/12-tola-password-changed.png)

She could open the Sales folder, but not the Finance folder.

![Sales folder opens](images/14-tola-sales-folder-opens.png)
![Finance folder denied](images/15-tola-finance-denied.png)

**MFA:** when I signed in as Tola in a browser, Microsoft showed the "Let's keep your account secure" screen to set up the Authenticator app. I had trouble signing in at first, but I could sign in to the Windows 11 machine with the same account. I came back later and finished the setup: Microsoft Authenticator was added and became her default sign-in method.

![MFA prompt](images/13-tola-mfa-prompt.png)
![Authenticator added](images/31-tola-authenticator-added.png)
![Tola's sign-in methods](images/32-tola-security-info.png)

## Part 3: Mover. Tola moves to Finance

**Ticket:** "Tola Bello is moving from Sales to Finance. Update her access."

```powershell
$fin = "OU=Finance department,DC=davmauresources,DC=com"
Remove-ADGroupMember -Identity "SG-Sales administrator" -Members tbello -Confirm:$false
Add-ADGroupMember -Identity "SG-Finance" -Members tbello
Set-ADUser tbello -Department Finance
Move-ADObject -Identity (Get-ADUser tbello).DistinguishedName -TargetPath $fin
Start-ADSyncSyncCycle -PolicyType Delta
```

After she signed out and in again, the Finance folder opened and the Sales folder was denied. Group changes only apply at the next sign-in.

![Finance folder opens](images/17-tola-finance-folder-opens.png)
![Sales folder denied](images/18-tola-sales-folder-denied.png)

Entra ID showed her in the Finance group:

![Tola in SG-Finance in Entra](images/19-tola-in-finance-group-entra.png)

## Part 4: Leaver. Ken Obi leaves

**Ticket:** "Ken Obi's last day is today. Remove his access."

I disabled first, so he could not sign in while I worked on the rest.

```powershell
Disable-ADAccount -Identity kobi
Set-ADAccountPassword -Identity kobi -Reset -NewPassword (Read-Host -AsSecureString "Random long password")
Remove-ADGroupMember -Identity "SG-Sales administrator" -Members kobi -Confirm:$false
Set-ADUser kobi -Description "Disabled <date>, leaver ticket"
Move-ADObject -Identity (Get-ADUser kobi).DistinguishedName -TargetPath "OU=Disabled Users,$base"
Start-ADSyncSyncCycle -PolicyType Delta
```

Afterwards, Ken could not sign in, either on Microsoft's sign-in page or on the Windows 11 machine.

![Microsoft sign-in refused](images/20-ken-cloud-sign-in-refused.png)
![Windows sign-in refused](images/21-ken-windows-sign-in-refused.png)

In Entra ID, Ken's account status shows **Disabled**, with 0 group memberships, 0 assigned roles and 0 licences. I hid my admin account details at the top of the page.

![Ken disabled in Entra ID](images/35-ken-disabled-in-entra.png)

Then I used **Revoke sessions** on his account, so any sign-in he already had open would stop working. Entra ID asked me to confirm.

![Revoke sessions](images/36-ken-revoke-sessions.png)

In real life I would keep a leaver's account for a set time (for example 30 days) in case the manager needs his files or mailbox, and then delete it.

## Part 5: Roles. Hana Lee on the help desk

**Ticket:** "Hana Lee joins the help desk. She needs to reset passwords for staff, and nothing else."

I created two cloud-only users in Entra ID (created in Entra, not in Active Directory): Hana Lee and Test Staff.

![Create Hana](images/22-create-hana.png)
![Create Test Staff](images/23-create-test-staff.png)

I gave Hana the **Helpdesk Administrator** role only, not Global Administrator.

![Helpdesk Administrator assignments](images/24-helpdesk-administrator-assignments.png)

Then I signed in as Hana in a private window and tested.

![Hana signed in](images/25-hana-signed-in.png)

Hana's security info page shows she has Microsoft Authenticator (push MFA) and a phone number set up as sign-in methods. I hid the phone number and device name.

![Hana's sign-in methods](images/30-hana-security-info.png)

- **Reset a password:** it worked. Hana reset Test Staff's password.

  ![Reset panel for Test Staff](images/33-hana-reset-panel-test-staff.png)
  ![Password reset worked](images/26-hana-reset-password-worked.png)

  When Hana tried to reset her own password in the admin centre, Microsoft sent her to her own Security info page instead.

- **Resetting an administrator's password:** Hana tried to reset my admin account's password. Microsoft said "We could not reset the password for this user". This fits how help desk roles work: they can reset passwords for ordinary users, not for administrators. I hid my admin account's name.

  ![Reset on the admin account refused](images/34-hana-reset-admin-refused.png)

- **Admin centre:** on the Active users page, Hana could see users and reset passwords, but I did not see an "Add a user" button.

  ![Hana's Active users view](images/27-hana-active-users.png)

- **Role removed:** after I took the role away, Microsoft said her account does not have permission to view or manage that page in the Microsoft 365 admin centre.

  ![Role removed](images/28-hana-role-removed.png)

**Password writeback:** when I tried to reset the password of a user that is synced from Active Directory, Entra ID said it could not, because password writeback is not turned on in my tenant. This was expected. A synced user's password is managed in Active Directory.

![Writeback message](images/29-password-writeback-error.png)

## Part 6: Three break/fix tickets with Ada Eze

I caused three common faults on purpose, then found the cause and fixed each one, as on a help desk.

### Ticket 1: "The new starter cannot open the Finance folder"

I created **Ada Eze** (`aeze`) as a Finance starter and did not add her to the Finance group. She signed in on the Windows 11 machine and tried `\\WINDOWSERVER01\Finance`.

![Finance denied](images/37-ticket1-finance-denied.png)

**What I found:** I ran `Get-ADPrincipalGroupMembership aeze | Select Name`. She was only in Domain Users. I had also created her in the LabUsers OU by mistake (see the problems table).

![Ada created](images/38-ticket1-ada-created.png)
![Groups before](images/39-ticket1-groups-before.png)

**Cause:** the Finance folder is opened by the `SG-Finance` group, and she was not in it.

**Fix:** `Add-ADGroupMember -Identity "SG-Finance" -Members aeze`, then checked the group list again. I then signed Ada out and back in, because group changes only apply at the next sign-in. After that the Finance folder opened (it is empty, which is why it shows no files).

![Added to group](images/40-ticket1-added-to-group.png)
![Finance opens](images/41-ticket1-finance-opens.png)

I also moved her into the Finance department OU. The first try failed with error 8329 because I mistyped the OU path. It worked after I typed it correctly.

![Move error](images/51-ada-move-error-8329.png)
![In Finance OU](images/52-ada-in-finance-ou.png)

### Ticket 2: "A user who changed team can still see the old folder"

I moved Ada from Finance to IT while she was signed in: removed her from `SG-Finance` and added her to `SG-IT`.

![Groups changed](images/42-ticket2-groups-changed.png)

**What I saw:** she could still open the Finance folder.

![Finance still opens](images/43-ticket2-finance-still-opens.png)

**Cause:** group changes only apply when the user signs in again. Her current session still had the old group.

**Fix:** she signed out and back in. After that Finance was refused and the IT folder opened.

![Finance denied](images/45-ticket2-finance-denied.png)
![IT opens](images/44-ticket2-it-opens.png)

### Ticket 3: "The leaver still shows as enabled in the cloud"

I checked Ada in Microsoft Entra ID first. Her account status was Enabled.

![Entra enabled](images/46-ticket3-entra-enabled-before.png)

I disabled her in Active Directory and did not run a sync.

![AD disabled](images/47-ticket3-ad-disabled.png)

**What I saw:** after about 5 minutes I refreshed Entra ID and she still showed **Enabled**.

![Still enabled](images/48-ticket3-entra-still-enabled.png)

**Cause:** Entra ID only learns about the change at the next sync.

**Fix:** I ran `Start-ADSyncSyncCycle -PolicyType Delta`, waited about 5 minutes and refreshed. Her account then showed **Disabled**. I then used **Revoke sessions** on her account.

![Disabled after sync](images/49-ticket3-entra-disabled-after-sync.png)
![Sessions revoked](images/50-ticket3-revoke-sessions.png)

**Lesson:** for a leaver, disable the account in Active Directory, run a sync, check Entra ID, then revoke sessions. Do not tell the manager the leaver is blocked until the cloud shows it.

## Problems and fixes

| Problem | Cause | Fix |
|---|---|---|
| A block of PowerShell did nothing when pasted | I had wrapped the whole block in curly braces `{ }`, which PowerShell treats as stored text, not a command | Paste it without the outer braces |
| `Move-ADObject` said the TargetPath was empty | `$fin` was empty because I had opened a new PowerShell window, and variables are lost when a window closes | Set `$fin` again, or type the full address |
| `Move-ADObject` said the object's parent "is either uninstantiated or deleted" | The destination address was wrong, because `$base` was empty in a new window | Set `$base` again, check the OU exists, then retry |
| `New-ADUser` failed with "a positional parameter cannot be found" | I typed a department name with a space without quotes | Put names with spaces in quotes: `"Sales administrator"` |
| A check showed `Enable` as empty | I typed `Enable`, but the property is `Enabled` | Use `Enabled` |
| Ada was created in the LabUsers OU, not Finance, and the move failed with error 8329 | `$fin` held a different path in my first window, and then I mistyped the OU path | Typed the OU path correctly and moved her |
| New-ADUser said "positional parameter cannot be found" for `Enabled` | I left the dash off `-Enabled` and `-ChangePasswordAtLogon` | Put `-` before every parameter name |
| Hana could not reset a synced user's password | Password writeback is not enabled in my tenant | Expected. Test password resets on cloud-only users |

## What I learned

- An OU and a group do different jobs. The OU decides where an account sits and which policies apply. The group decides which folders it can open. A mover needs both changed.
- Group changes only apply when the user signs in again. This was ticket 2.
- Entra ID only shows a change after a sync, so a leaver can look enabled in the cloud for a few minutes.
- Disabling an account first, before anything else, stops the person signing in while I finish.
- A help desk role can be given with very little access. Testing what the role can and cannot do is the only way to be sure.
- PowerShell variables are lost when a window closes, so I now set `$base` and `$fin` at the start of every window.

## Not covered

- **Access review:** I did not run the mock access review (exporting group members and removing access that should not be there).
- **Evidence gaps:** I do not have screenshots of the commands for the mover and leaver steps, of Ken in the Disabled Users OU, or of Tola's groups in Active Directory after the move. Only the results are shown.
- **Hana's limits:** I did not test the "Add a user" action directly. I only saw that the button was missing.
- **No Microsoft 365 licences:** my tenant has only one licence seat.
- No HR system, no manager approval step, no deleting accounts after a retention period, and no password writeback.
- The test users (Tola, Ken, Hana, Test Staff) are made up. I have not said whether I deleted them.

## All the commands in one place

| Command | What it does |
|---|---|
| `Get-ADOrganizationalUnit -Filter * \| Format-Table Name, DistinguishedName` | Lists the OUs and their addresses |
| `New-ADOrganizationalUnit -Name ... -Path $base` | Creates an OU |
| `New-Item -ItemType Directory` | Creates a folder |
| `New-SmbShare` | Shares a folder on the network |
| `icacls` | Sets who can open a folder |
| `New-ADUser` | Creates a user account |
| `Add-ADGroupMember` | Puts a user in a group |
| `Remove-ADGroupMember` | Takes a user out of a group |
| `Get-ADPrincipalGroupMembership` | Lists a user's groups |
| `Set-ADUser` | Changes a user's details, such as the department |
| `Move-ADObject` | Moves an account to another OU |
| `Disable-ADAccount` | Disables an account |
| `Set-ADAccountPassword -Reset` | Resets a password |
| `Start-ADSyncSyncCycle -PolicyType Delta` | Syncs changes to Microsoft Entra ID |

## Skills shown
Active Directory user and group management, OUs, folder permissions, hybrid identity (Entra Connect sync), joiner, mover and leaver steps, role-based admin with least privilege, PowerShell, troubleshooting, documentation.
