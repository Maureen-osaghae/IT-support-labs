<#
.SYNOPSIS
    Creates Active Directory users from the NEWUSERS.CSV layout.

.DESCRIPTION
    Expected columns: FirstName, Initials, LastName, Username, Email, StreetAddress, City, ZipCode,
    State, Country, Department, Password, JobTitle, Company, OU

    For each row the script:
      - checks the row (names, username, email format and domain)
      - skips rows with a problem and says why, so you can fix the CSV and run again
      - skips users that already exist (safe to run twice)
      - creates the OU if it is missing
      - creates the user with the password from the CSV (or a typed-in password if the cell is empty)
      - makes the user change the password at first sign-in
    A log file is written. Passwords are never written to the log.

.EXAMPLE
    .\NEW-BulkADUsers.ps1 -CsvPath .\NEWUSERS.CSV -WhatIf
    Dry run. Changes nothing.

.EXAMPLE
    .\NEW-BulkADUsers.ps1 -CsvPath .\NEWUSERS.CSV
#>
#Requires -Modules ActiveDirectory
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [string] $CsvPath,
    [string] $UpnSuffix = (Get-ADDomain).DNSRoot,
    [string] $LogPath   = ".\bulk-create-log.csv"
)

$ErrorActionPreference = "Stop"

# 1. Read the CSV and check the columns
$rows = Import-Csv -Path $CsvPath
if (-not $rows) { throw "The CSV file is empty." }

$required = "FirstName","LastName","Username","Email","Department","JobTitle","OU"
$columns  = $rows[0].PSObject.Properties.Name
$missing  = $required | Where-Object { $_ -notin $columns }
if ($missing) { throw "The CSV is missing these columns: $($missing -join ', ')" }

# Used only for rows with an empty Password cell
$typedPassword = $null

$domainDn = (Get-ADDomain).DistinguishedName

$log = foreach ($row in $rows) {
    $first = "$($row.FirstName)".Trim()
    $last  = "$($row.LastName)".Trim()
    $sam   = "$($row.Username)".Trim().ToLower()
    $email = "$($row.Email)".Trim()
    $dept  = "$($row.Department)".Trim()
    $ouDn  = ("$($row.OU)".Trim()) -replace ",\s+", ","     # removes spaces after commas
    $name  = "$first $last"

    $result = [ordered]@{ Name = $name; Username = $sam; Status = ""; Detail = "" }

    # 2. Check the row
    $problem = $null
    if (-not $first -or -not $last)                 { $problem = "First name or last name is missing" }
    elseif (-not $sam)                              { $problem = "Username is missing" }
    elseif ($sam.Length -gt 20)                     { $problem = "Username is longer than 20 characters" }
    elseif ($email -notmatch '^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$') { $problem = "Email is not valid: '$email'" }
    elseif ($email.Split("@")[1] -ne $UpnSuffix)    { $problem = "Email domain '$($email.Split('@')[1])' does not match $UpnSuffix" }
    elseif (-not $ouDn)                             { $problem = "OU is missing" }
    if ($problem) {
        $result.Status = "Skipped"; $result.Detail = $problem
        [pscustomobject]$result; continue
    }

    try {
        # 3. Already there?
        $samSafe = $sam -replace "'", "''"
        if (Get-ADUser -Filter "SamAccountName -eq '$samSafe'" -ErrorAction SilentlyContinue) {
            $result.Status = "Skipped"; $result.Detail = "User already exists"
            [pscustomobject]$result; continue
        }

        # 4. Make sure the OU exists (only simple OU=Name,<domain> paths are created)
        $ouExists = $false
        try { $null = Get-ADOrganizationalUnit -Identity $ouDn; $ouExists = $true } catch { }
        if (-not $ouExists) {
            if ($ouDn -match '^OU=([^,]+),(.+)$') {
                if ($PSCmdlet.ShouldProcess($ouDn, "Create OU")) {
                    New-ADOrganizationalUnit -Name $Matches[1] -Path $Matches[2]
                }
            }
            else { throw "OU path not understood: $ouDn" }
        }

        # 5. Password
        $plain = "$($row.Password)"
        if ($plain) {
            $securePassword = ConvertTo-SecureString $plain -AsPlainText -Force
        }
        else {
            if (-not $typedPassword) { $typedPassword = Read-Host "Temporary password for rows with no password" -AsSecureString }
            $securePassword = $typedPassword
        }

        # 6. Create the user
        $params = @{
            Name                  = $name
            GivenName             = $first
            Surname               = $last
            DisplayName           = $name
            SamAccountName        = $sam
            UserPrincipalName     = "$sam@$UpnSuffix"
            EmailAddress          = $email
            Path                  = $ouDn
            Department            = $dept
            Title                 = "$($row.JobTitle)".Trim()
            AccountPassword       = $securePassword
            ChangePasswordAtLogon = $true
            Enabled               = $true
        }
        # Optional details, only if the cell has something in it
        if ("$($row.Initials)".Trim())      { $params.Initials      = "$($row.Initials)".Trim() }
        if ("$($row.StreetAddress)".Trim()) { $params.StreetAddress = "$($row.StreetAddress)".Trim() }
        if ("$($row.City)".Trim())          { $params.City          = "$($row.City)".Trim() }
        if ("$($row.ZipCode)".Trim())       { $params.PostalCode    = "$($row.ZipCode)".Trim() }
        if ("$($row.State)".Trim())         { $params.State         = "$($row.State)".Trim() }
        if ("$($row.Country)".Trim())       { $params.Country       = "$($row.Country)".Trim() }
        if ("$($row.Company)".Trim())       { $params.Company       = "$($row.Company)".Trim() }

        if ($PSCmdlet.ShouldProcess($name, "Create AD user $sam")) {
            New-ADUser @params
            $result.Status = "Created"
        }
        else {
            $result.Status = "WhatIf"; $result.Detail = "Dry run, nothing changed"
        }
    }
    catch {
        $result.Status = "Failed"; $result.Detail = $_.Exception.Message
        # If the password is rejected, Windows can leave a disabled account behind.
        # Any account that exists now was left by this failed attempt, so remove it.
        $leftover = Get-ADUser -Filter "SamAccountName -eq '$sam'" -ErrorAction SilentlyContinue
        if ($leftover) {
            Remove-ADUser -Identity $leftover -Confirm:$false
            $result.Detail += " (half-made account removed)"
        }
    }
    [pscustomobject]$result
}

# 7. Results
$log | Format-Table -AutoSize
$log | Export-Csv -Path $LogPath -NoTypeInformation
Write-Host ("Created: {0}  Skipped: {1}  Failed: {2}" -f
    ($log | Where-Object Status -eq "Created").Count,
    ($log | Where-Object Status -eq "Skipped").Count,
    ($log | Where-Object Status -eq "Failed").Count)
Write-Host "Log saved to $LogPath"
