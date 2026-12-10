# Windows 11 Client Joined to a Domain, with Group Policy

A help desk role looks after both users and their computers. In this lab I joined a Windows 11 virtual machine to my Active Directory domain, signed in as a lab user, applied three Group Policy settings, and then broke things on purpose to practise finding the cause and fixing it.

## About this lab

This lab builds on the Windows Server 2025 domain controller from my [Hybrid Identity lab](../hybrid-identity-lab/) and the users from my [Bulk Create AD Users lab](../bulk-ad-users-powershell/). All users are made-up test accounts. I designed the procedure with help from an AI assistant (Claude). I then ran every step myself on my own virtual machines and took the screenshots below.

## Goal

Join a client computer to the domain, apply policies to users, and learn to find out why a policy or a domain connection stops working.

## What I built

- A Windows 11 virtual machine in VirtualBox (4 GB RAM, 2 CPUs, 64 GB disk)
- The computer joined to `davmauresources.com` and moved into its own OU, `LabComputers`
- A shared folder on the server, `\\WINDOWSERVER01\Shared`
- Three policies: a minimum password length of 10, a mapped shared drive (S:), and a blocked Control Panel
- Two repaired faults that I caused on purpose (DNS and a removed share)

## Environment

| Part | Details |
|---|---|
| Server | Windows Server 2025, domain controller and DNS, `WINDOWSERVER01`, IP `192.168.0.200` |
| Client | Windows 11 (build 26300), 4 GB RAM, 2 CPUs, 64 GB disk, UEFI, TPM 2.0, Secure Boot |
| Network | Both machines on a bridged adapter |
| Domain | `davmauresources.com` |
| Test users | `jeze` (Jerry Eze) and `ktony` (Kate Tony), both in the `LabUsers` OU |

## Steps and results

### 1. Prepare the server
First I checked the server's clock, then wrote down its IP address and name. I will need the IP to point the client at the domain.

```powershell
Get-Date -Format u
Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -notlike "169.*" | Select-Object IPAddress, InterfaceAlias
$env:COMPUTERNAME
```

![Server IP and name](images/01-server-ip-and-name.png)

I took a VirtualBox snapshot called "Before lab1" so I could go back if something went wrong.

![Snapshot before the lab](images/02-snapshot-before-lab1.png)

I created an OU for computers, so that lab computers do not sit in the default Computers container.

```powershell
New-ADOrganizationalUnit -Name "LabComputers" -Path "DC=davmauresources,DC=com"
```

![LabComputers OU](images/03-labcomputers-ou.png)

I created a shared folder with one file in it, for the mapped drive later.

```powershell
New-Item -Path C:\Shares\Shared -ItemType Directory
New-SmbShare -Name "Shared" -Path C:\Shares\Shared -ReadAccess "Authenticated Users"
Set-Content -Path C:\Shares\Shared\Welcome.txt -Value "Welcome to the lab shared drive"
```

![Shared folder](images/04-shared-folder.png)

My old temporary passwords for the lab users were lost, so I set a new one for `jeze` and `ktony` and made both users change it at first sign-in. The password is typed at a prompt and shows as stars. Both accounts show `Enabled: True`.

```powershell
foreach ($u in "jeze","ktony") {
    Set-ADAccountPassword -Identity $u -Reset -NewPassword (Read-Host "Temporary password for $u" -AsSecureString)
    Set-ADUser -Identity $u -ChangePasswordAtLogon $true
}
Get-ADUser -Filter "SamAccountName -eq 'jeze' -or SamAccountName -eq 'ktony'" -Properties Enabled | Select-Object Name, Enabled
```

![Test user passwords set](images/05-test-user-passwords.png)

### 2. Create the Windows 11 virtual machine
I created a new VirtualBox machine called `WIN11-01` from a Windows 11 ISO, with unattended install switched off.

![VM name and ISO](images/06-vm-name-and-iso.png)

Memory 4096 MB, 2 CPUs and a 64 GB disk.

![VM hardware](images/07-vm-hardware.png)

After creating it I opened Settings > System. UEFI and Secure Boot are ticked and TPM is version 2.0, which Windows 11 needs.

![VM system settings](images/08-vm-system-settings.png)

The network adapter is set to Bridged, so the client is on the same network as the server.

![VM network settings](images/09-vm-network.png)

### 3. Install Windows 11 and skip the Microsoft account
At the "Let's set things up for your work or school" screen I chose **Domain join instead** under Sign-in options. This lets me make a local account and avoids the Microsoft account.

![Domain join instead](images/10-domain-join-instead.png)

I created a local administrator called `Labadmin` and signed in.

![Local admin sign-in screen](images/11-local-admin-signin.png)

Then I took a snapshot called "Clean windows 11".

![Clean Windows 11 snapshot](images/12-snapshot-clean-windows-11.png)

### 4. Point the client at the server and join the domain
A domain join only works if the client uses the server for DNS. I set the client's DNS to the server's IP, then tested:

```powershell
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 192.168.0.200
Clear-DnsClientCache
nslookup davmauresources.com
ping davmauresources.com
```

First I checked the adapter name and the clock on the client, and later renamed the computer:

```powershell
Get-NetAdapter | Select-Object Name, Status
Get-Date -Format u
Rename-Computer -NewName "WIND11-01"
```

I renamed the computer to `WIND11-01` and joined it to `davmauresources.com` from System Properties (`sysdm.cpl`), with my domain admin account. Then I restarted. (The virtual machine is called `WIN11-01` in VirtualBox but the computer inside it is `WIND11-01`. I typed the name with an extra D by mistake and kept it, since it worked.)

I did not take screenshots of the join dialogs while I was joining. I took these afterwards as proof. System Properties shows the computer is a member of the domain `davmauresources.com`, and PowerShell shows `PartOfDomain: True`.

![Domain membership in System Properties](images/33-domain-membership-dialog.png)

```powershell
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain
```

![PartOfDomain is True](images/34-part-of-domain.png)

For the join to work the clocks must be within 5 minutes. I checked each one with `Get-Date -Format u`. Both are within about a minute of each other. The server is first, then the client. (I took these two after the join, at 13:25 and 13:26 UTC on 09/12/2026.)

![Server clock](images/31-clock-server.png)

![Client clock](images/32-clock-client.png)

On the server, `Get-ADComputer` shows the new computer in the default Computers container.

```powershell
Get-ADComputer WIND11-01 | Select-Object Name, DistinguishedName
```

![Computer in the domain](images/13-computer-in-domain.png)

I then moved it into my `LabComputers` OU:

```powershell
Get-ADComputer WIND11-01 | Move-ADObject -TargetPath "OU=LabComputers,DC=davmauresources,DC=com"
Get-ADComputer WIND11-01 | Select-Object Name, DistinguishedName
```

![Computer moved to the OU](images/14-computer-moved-to-ou.png)

### 5. Group Policy: a minimum password length
I did this before the first user sign-in, so the first forced password change would test it.

I opened Group Policy Management on the server.

![Group Policy Management](images/15-group-policy-management.png)

In the Default Domain Policy I set **Minimum password length** to 10 characters (Computer Configuration > Policies > Windows Settings > Security Settings > Account Policies > Password Policy).

![Minimum password length set to 10](images/16-password-length-setting.png)

I checked it from PowerShell. The length is 10 and complexity is on.

```powershell
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, ComplexityEnabled
```

![Password policy check](images/17-password-policy-check.png)

### 6. First sign-in as a lab user
On the client I chose **Other user** and signed in as `DAVMAURESOURCES\jeze` with the temporary password. Windows said the password must be changed before signing in.

![Password must be changed](images/18-forced-password-change.png)

I tried a 6-character password first. It was refused with a message about length, complexity or history. This shows the new rule working.

![Short password refused](images/19-short-password-refused.png)

I then used a 12-character password that meets the rules, and it was accepted.

![Password changed](images/20-password-changed.png)

### 7. Group Policy: a mapped shared drive
In Group Policy Management I created a policy called **Mapped Shared Drive** and linked it to the `LabUsers` OU.

![New GPO](images/21-new-gpo.png)

In the policy I added a drive map under User Configuration > Preferences > Windows Settings > Drive Maps: action Create, location `\\WINDOWSERVER01\Shared`, reconnect ticked, label "Shared", drive letter S.

![Drive map setting](images/22-drive-map-setting.png)

On the client I refreshed the policy:

```powershell
gpupdate /force
```

![gpupdate](images/23-gpupdate.png)

After signing out and in as `jeze`, **Shared (S:)** shows in File Explorer under Network locations.

![S drive appears](images/24-drive-appears.png)

### 8. Group Policy: block the Control Panel
I created a second policy, **Block Control Panel**, linked to `LabUsers`. It turns on *Prohibit access to Control Panel and PC settings* (User Configuration > Policies > Administrative Templates > Control Panel).

I did not screenshot the setting when I first set it on 05/12, and the result is below. I switched the policy off on 07/12 so it would not get in the way of my other tickets. On 09/12 I set it to Enabled again in the Block Control Panel policy and took this screenshot.

![Block Control Panel policy setting is Enabled](images/35-block-control-panel-setting.png)

When I checked the policy later, it also showed **Enforced: Yes** on the link to LabUsers. I did not choose this on purpose. It makes this policy override others, and nothing in this lab conflicts with it.

On the client, opening Settings as `jeze` gives "This operation has been cancelled due to restrictions in effect on this computer".

![Control Panel blocked](images/25-control-panel-blocked.png)

```powershell
gpupdate /force
gpresult /r /scope:user
```

`gpresult /r /scope:user` lists both policies under Applied Group Policy Objects. It also shows the user is in `OU=LabUsers`, and that policy was applied from `WindowServer01`.

![gpresult](images/26-gpresult.png)

## Tickets I fixed

I caused each fault on purpose, as if a user had reported it, and wrote down the checks and the fix.

| Ticket | Cause | How I found it | Fix |
|---|---|---|---|
| "I can't reach the domain" | Client DNS pointed at a public server (`8.8.8.8`) instead of my server | `nslookup davmauresources.com` was answered by `dns.google` with a public address, not the server's | Set the client DNS back to `192.168.0.200` and cleared the DNS cache. `nslookup` then answered from the server and `ping` replied (0% loss) |
| "My S drive has a red cross" | The share was removed from the server | The S: drive showed a red cross in File Explorer | Re-created the share with `New-SmbShare`. The drive came back |
| "My policies stopped working" | The user was moved out of the `LabUsers` OU into the default Users container, so the policies linked to `LabUsers` no longer applied | The user's location in Active Directory showed `CN=Users`. Settings opened normally, so the Control Panel block was not applying | Moved the user back to `OU=LabUsers`. `gpresult` then listed both policies and the OU path again |

### Ticket 1: DNS
I set the client's DNS to `8.8.8.8` to break it. `nslookup` was answered by Google. I set it back to the server and checked again.

```powershell
# Break
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 8.8.8.8
Clear-DnsClientCache

# Check
nslookup davmauresources.com
ping davmauresources.com

# Fix
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 192.168.0.200
Clear-DnsClientCache
nslookup davmauresources.com
```

![Ticket 1: DNS](images/27-ticket1-dns.png)

### Ticket 2: the share
On the server I removed the share. On the client, S: showed a red cross.

```powershell
Remove-SmbShare -Name Shared -Force
```

![Ticket 2: red cross](images/28-ticket2-red-cross.png)

I created the share again on the server.

```powershell
New-SmbShare -Name "Shared" -Path C:\Shares\Shared -ReadAccess "Authenticated Users"
```

![Ticket 2: fix](images/29-ticket2-fix.png)

The drive works again.

![Ticket 2: fixed](images/30-ticket2-fixed.png)

### Ticket 3: the user is in the wrong OU
On the server I moved `jeze` out of the `LabUsers` OU into the default Users container, as if someone had moved the account by mistake. The user's location now ends `CN=Users`.

```powershell
Get-ADUser jeze | Move-ADObject -TargetPath "CN=Users,DC=davmauresources,DC=com"
Get-ADUser jeze | Select-Object Name, DistinguishedName
```

![Ticket 3: break](images/36-ticket3-break.png)

On the client, after signing in again as `jeze`, Settings opened normally, even though the Control Panel block should stop it. So the policy was not applying. (The S: drive stayed in File Explorer. See the note below on why.)

![Ticket 3: Settings opens](images/37-ticket3-settings-opens.png)

I moved the user back to the `LabUsers` OU. The location ends `OU=LabUsers` again.

```powershell
Get-ADUser jeze | Move-ADObject -TargetPath "OU=LabUsers,DC=davmauresources,DC=com"
Get-ADUser jeze | Select-Object Name, DistinguishedName
```

![Ticket 3: fix](images/38-ticket3-fix.png)

On the client I ran these two commands as `jeze`, in a normal (not administrator) PowerShell window.

```powershell
gpupdate /force
gpresult /r /scope:user
```

![gpupdate and gpresult](images/39-ticket3-gpupdate-gpresult.png)

The user's location is `OU=LabUsers` again, and Mapped Shared Drive and Block Control Panel are both listed under Applied Group Policy Objects.

![Policies applied again](images/40-ticket3-policies-applied-again.png)

**Why the S: drive did not disappear:** the drive map uses the action *Create* with *Reconnect* ticked. That makes a normal, lasting drive, and Windows does not remove it when the policy stops applying. The Control Panel block is an Administrative Templates setting, which Windows does remove when the policy stops applying. So the Settings app is a better test of whether a policy applies.

## Problems and fixes

| Problem | Cause | Fix |
|---|---|---|
| A short password was refused at the first sign-in | This is what the new 10-character rule is meant to do | Used a 12-character password |
| `gpresult` said the user has no RSOP data | I ran it in an Administrator window that was running as a different user than the one signed in | Ran it as the signed-in user, in a normal PowerShell window |
| The S: drive stayed after the user was moved out of the OU | The drive map is a lasting drive (*Create*, *Reconnect*), so it is not removed when the policy stops applying | Used the Settings block and `gpresult` to prove the policy had stopped applying |
| I could not use my old temporary passwords for the lab users | I no longer knew them | Reset them with `Set-ADAccountPassword -Reset` and made users change them at first sign-in |
| The computer name inside Windows (`WIND11-01`) does not match the VirtualBox name (`WIN11-01`) | A typing mistake when renaming | I kept it. It works. Next time I will copy the name |

## What I learned

- A domain join depends on DNS. The client must use the domain controller as its DNS server, or it cannot find the domain.
- Group Policy for users follows the OU the user is in. If a user is in the wrong OU, the policies do not apply.
- `gpupdate /force` refreshes policy, and `gpresult /r /scope:user` shows which policies applied and where the user sits in the directory.
- A forced password change is a good place to test a password rule.
- A mapped drive created by Group Policy can stay after the policy stops applying. To test whether a policy applies, I should use a setting Windows removes, such as the Control Panel block, and `gpresult`.
- Tickets are easier when I check in a fixed order: can the computer find the server (DNS), does the share exist, and is the user in the right OU.

## Not covered

- I did not take screenshots of the DNS result before I joined the domain or of the join dialogs while joining. The Ticket 1 screenshot shows the DNS fault, and the join proof is in step 4. The clock screenshots were taken after the join, not before.
- For Ticket 3 I did not capture `gpresult` showing the policies missing while the user was in the wrong OU. I show that the policy was not applying with the Settings screenshot instead.
- I did not test a user from another department, or apply a policy to the `LabComputers` OU.
- I used one client machine only.

## All the commands in one place

| Where | Command | What it does |
|---|---|---|
| Server and client | `Get-Date -Format u` | Shows the clock in UTC, to compare both machines |
| Server | `Get-NetIPAddress -AddressFamily IPv4 \| Where-Object IPAddress -notlike "169.*" \| Select-Object IPAddress, InterfaceAlias` | Shows the server's IP address |
| Server | `$env:COMPUTERNAME` | Shows the server's name |
| Server | `New-ADOrganizationalUnit -Name "LabComputers" -Path "DC=davmauresources,DC=com"` | Creates the OU for computers |
| Server | `New-Item`, `New-SmbShare`, `Set-Content` (see step 1) | Creates the shared folder and a welcome file |
| Server | `Set-ADAccountPassword -Reset`, `Set-ADUser -ChangePasswordAtLogon $true`, `Get-ADUser … -Properties Enabled` | Sets a new temporary password for the test users and checks they are enabled |
| Client | `Get-NetAdapter \| Select-Object Name, Status` | Shows the network adapter name |
| Client | `Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 192.168.0.200` | Points the client's DNS at the server |
| Client | `Clear-DnsClientCache` | Clears old DNS answers |
| Client | `nslookup davmauresources.com` | Checks which DNS server answers and what it says |
| Client | `ping davmauresources.com` | Checks the client can reach the server |
| Client | `Rename-Computer -NewName "WIND11-01"` | Renames the computer before the join |
| Client | `Get-CimInstance Win32_ComputerSystem \| Select-Object Name, Domain, PartOfDomain` | Proves the computer is in the domain |
| Server | `Get-ADComputer WIND11-01 \| Select-Object Name, DistinguishedName` | Shows where the computer is in Active Directory |
| Server | `Get-ADComputer WIND11-01 \| Move-ADObject -TargetPath "OU=LabComputers,DC=davmauresources,DC=com"` | Moves the computer into its OU |
| Server | `Get-ADDefaultDomainPasswordPolicy \| Select-Object MinPasswordLength, ComplexityEnabled` | Checks the password rule |
| Client | `gpupdate /force` | Refreshes Group Policy now |
| Client | `gpresult /r /scope:user` | Lists the policies applied to the signed-in user, and the user's OU |
| Server | `Remove-SmbShare -Name Shared -Force` | Ticket 2: breaks the share |
| Server | `New-SmbShare -Name "Shared" -Path C:\Shares\Shared -ReadAccess "Authenticated Users"` | Ticket 2: repairs the share |
| Server | `Get-ADUser jeze \| Move-ADObject -TargetPath "CN=Users,DC=davmauresources,DC=com"` | Ticket 3: breaks it by moving the user out of the OU |
| Server | `Get-ADUser jeze \| Move-ADObject -TargetPath "OU=LabUsers,DC=davmauresources,DC=com"` | Ticket 3: puts the user back |

I also used these tools with the mouse: Group Policy Management, System Properties (`sysdm.cpl`) and VirtualBox.

## Skills shown

Windows 11, Active Directory, DNS, domain join, Group Policy, Group Policy Preferences, OUs, user password policy, troubleshooting with `nslookup`, `gpupdate` and `gpresult`, VirtualBox, documentation.
