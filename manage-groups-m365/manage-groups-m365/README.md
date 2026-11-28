# Managing Groups in the Microsoft 365 Admin Center

A group lets you give access to many people at once instead of one person at a time. In this lab I created a security group called **HR** in the Microsoft 365 admin center, added an owner and five members, and looked at the different group types.

## About this lab

I did this lab in my own Microsoft 365 tenant while working through the group management module of my SC-300 (Microsoft Identity and Access Administrator) course at QA. The course shows the idea; the build, the screenshots and these notes are mine. The users are made-up test accounts.

## Goal

Practise creating and managing a group, and understand who is an owner, who is a member, and which group type to choose.

## What I built

- A cloud **security group** called **HR** (description: HR group)
- One **owner** and five **members**
- A look at the four group types the admin center supports

## Steps

### 1. Find the security groups
In the Microsoft 365 admin center I opened **Teams & groups**, then **Active teams & groups**, and chose the **Security groups** tab. I selected **Add a security group**.

![Active teams and groups, Security groups tab](images/01-find-security-groups.png)

### 2. Name the group
I named it **HR** and gave it the description **HR group**. The screen explains that security groups give people access to resources such as SharePoint sites, and can also include devices for mobile device management.

![Naming the HR group](images/02-name-the-group.png)

### 3. Check the role assignment setting
The Settings page has a box: **Azure AD roles can be assigned to the group**. I left it ticked. The screen warns that once it is set, the group's eligibility for role assignment is permanent, so it is worth deciding on purpose.

![Role assignment setting](images/03-role-assignment-setting.png)

### 4. Review and create
The review page showed group type Security, name HR, and role assignment Enabled. I chose **Create group**.

![Review and finish](images/04-review-and-create.png)

The admin center confirmed the group was created and said it would appear in the list within 5 minutes.

![HR group created](images/05-group-created.png)

### 5. Add an owner
I opened the HR group, went to the **Members** tab, and chose to manage owners. I added one owner from the list of users.

![Adding an owner](images/06-add-owner.png)

### 6. Add members
I then added five members the same way, by ticking each user.

![Adding five members](images/07-add-members.png)

The group's page now shows **1 owner and 5 members**. Under Roles it shows **No administrator access**, so having the role-assignment setting turned on does not give the group any admin rights by itself.

![HR group with 1 owner and 5 members](images/08-owner-and-members-summary.png)

### 7. Look at the group types
The admin center lists four kinds of group: Microsoft 365 groups (including Teams), distribution lists, mail-enabled security groups and security groups. The three tabs at the top show the first, second and fourth.

![Group type tabs](images/09-group-types.png)

## Result

The HR security group was created with one owner and five members, and the admin center showed it in the Security groups list. It is a cloud group, and I kept it in my tenant.

## What I learned

- A security group is the simplest way to give the same access to several people. Add the group to a resource once instead of adding each person.
- An **owner** manages the group. **Members** are the people the group applies to.
- Cloud groups are created and managed in the admin center. A group that comes from an on-premises Active Directory has to be managed there. I saw this in my Hybrid Identity lab, where Entra ID would not let me edit a synced group.
- The **role assignment** setting is permanent once it is turned on. I should only turn it on for a group that really needs to hold admin roles.
- The course notes that the admin center deletes groups one at a time, and that deleting many groups at once needs PowerShell. I did not test this.

## Not covered

I did not create the other group types (Microsoft 365 group, distribution list, mail-enabled security group). I did not delete the group, test deleting several groups at once, or use PowerShell. I also did not use the group to give access to a resource.

## Skills shown

Microsoft 365 admin center, security groups, group owners and members, group types, cloud and synced groups, access management.
