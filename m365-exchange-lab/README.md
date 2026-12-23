# Exchange Online admin: shared mailbox, permissions, distribution group and message trace

I set up a shared "Help Desk" mailbox and a "Sales Team" distribution group in Microsoft Exchange Online, gave one admin account only the permissions it needed, fixed one permission ticket, and used message trace to check delivery. I also checked the settings with PowerShell.

**What this shows:** shared mailboxes, Full Access and Send as permissions, distribution groups, message trace, and Exchange Online PowerShell.

## Environment

| Item | Detail |
|---|---|
| Tenant | Microsoft 365 Business Premium trial, domain davmauresources.com |
| Licences | One seat, used by my admin account. The made-up users Tola Bello and Hana Lee have no mailbox licence |
| Tools | Exchange admin center, Outlook on the web, Exchange Online PowerShell |
| Date | 22 December 2026 |

## Part 1: Shared mailbox

Before I started, the tenant had one mailbox: my admin account.

![Mailboxes before](images/01-mailboxes-before.png)

My first try, with the display name "Help Desk", failed with "The name is already being used. Please try another name." I did not find out which existing name clashed. I created it again as **HelpDesk** and it worked.

![Add shared mailbox](images/02-add-shared-mailbox.png)
![Name error](images/03-shared-mailbox-name-error.png)
![Created](images/04-shared-mailbox-created.png)

## Part 2: Permissions

The delegation page has three kinds of permission: Send as, Full Access (read and manage), and Send on behalf (in the "..." menu). I gave my admin account **Full Access** only, so it could open the mailbox but not send as it.

![Delegation page](images/05-delegation-before.png)
![Add Full Access](images/06-add-full-access.png)
![Saved](images/07-full-access-saved.png)

## Part 3: Ticket 1, "I can open the Help Desk mailbox but cannot send from it"

**What I saw:** the shared mailbox opened in Outlook on the web.

![Mailbox opens](images/08-shared-mailbox-opens.png)

When I sent a message from it, Outlook said "Couldn't send this message" and "You don't have permission to send messages from this mailbox."

![Send failed](images/09-send-failed.png)
![Permission message](images/10-send-denied-message.png)

**Cause:** the admin account had Full Access (read and manage) but no permission to send from the mailbox.

**What I tried:** I added **Send as** for the admin account. The PowerShell check in Part 6 shows Send as is set. But sending was still refused, and I did not find out why. Permission changes can take time to apply, but I did not confirm that.

**Fix that worked:** I added **Send on behalf** for the admin account instead. After that the message sent from HelpDesk arrived in the Help Desk inbox (subject "Helpdesk ticket"), and message trace shows it as **Delivered**.

![Send works](images/11-send-works-inbox.png)
![Trace delivered](images/18-trace-delivered.png)

My first message trace search showed "No data available". When I searched again later, the message appeared. I believe trace data takes a few minutes to show, but I did not time it.

![No data](images/17-trace-no-data.png)

## Part 4: Distribution group

I created a **Distribution** group called Sales Team (`salesteam@davmauresources.com`), with outside senders switched off and joining set to Closed. Members: Tola Bello and Hana Lee, then my admin account as well.

![Group type](images/12-group-type-distribution.png)
![Members](images/13-group-members.png)
![Address and settings](images/14-group-address-settings.png)
![Created](images/15-group-created.png)
![Members after](images/19-group-members-after.png)

## Part 5: Ticket 2 and message trace: "Mail to the Sales group"

I sent a message ("Sales team meeting.") from the HelpDesk mailbox to the Sales Team group address. Message trace shows it with the status **Expanded**, which means Exchange split the group address into its members.

![Trace setup](images/16-message-trace-setup.png)
![Trace expanded](images/20-trace-expanded.png)

**What I noticed:** my admin account is in the group and has a mailbox licence, so I received the message. Tola and Hana have no licence, so they have no mailbox. I could not see the message in their mailboxes, and the trace screenshot shows only the "Expanded" line, so I cannot show what happened for them.

**My conclusion:** a group member without a licence has no mailbox to receive group mail. To fix it the manager would need a free licence for that person. I have only one seat, so I did not fix this.

## Part 6: PowerShell checks

I installed the Exchange Online module and connected.

![Connect](images/21-powershell-connect.png)

| Check | What it showed |
|---|---|
| `Get-Mailbox -RecipientTypeDetails SharedMailbox` | One shared mailbox, HelpDesk |
| `Get-MailboxPermission` | My admin account has Full Access |
| `Get-RecipientPermission` | My admin account has Send as. (Sending was still refused until I added Send on behalf) |
| `Get-DistributionGroupMember -Identity salesteam` | Three members: my admin account, Tola Bello, Hana Lee |

![Shared mailbox](images/22-ps-shared-mailbox.png)
![Full Access](images/23-ps-mailbox-permission.png)
![Send as](images/24-ps-send-as.png)
![Group members](images/25-ps-group-members.png)

## Problems and fixes

| Problem | Cause | Fix |
|---|---|---|
| Shared mailbox creation failed: "The name is already being used" | A name clash. I did not find which name | Created it as HelpDesk |
| I could open the shared mailbox but not send from it | Full Access gives read access only. Send as was added but sending was still refused, and I did not find out why | Added Send on behalf, and sending worked |
| Message trace showed "No data available" | I believe the data was not ready yet | Searched again later |
| A licensed member got the group mail, unlicensed members have no mailbox | Mailboxes need a licence | Not fixed, because I have no free seat |

## What I learned

- Full Access lets someone read a shared mailbox. Sending from it needs a separate permission, either Send as or Send on behalf. When Send as did not work for me, Send on behalf did.
- "Expanded" in message trace means the group address was split into its members.
- A person without a licence has no mailbox, so group mail to them has nowhere to go.
- The same checks can be done in the admin center and in PowerShell.

## Not covered

- I do not have a screenshot of adding Send as or Send on behalf in the admin center. The PowerShell output shows Send as only, so I have no PowerShell proof of Send on behalf.
- I did not find out why Send as did not work for me.
- All the mail stayed inside my own tenant. I did not send to outside addresses.
- I do not have a screenshot of the group message in my own inbox, or of what happened for Tola and Hana.
- No out-of-office replies, shared calendars, mailbox exports or mail flow rules.
- No SharePoint or Outlook client support for users.
- My trial tenant ends on 25 December 2026.

## Skills shown
Exchange Online administration, shared mailboxes, mailbox permissions, distribution groups, message trace, Exchange Online PowerShell, troubleshooting, documentation.
