/*  AthenaCE - users with job titles, ready to be placed in groups.

    Schema:
      Users.uJobTitle  varchar(100) NULL   e.g. Chief Financial Officer, Billing Clerk
                       (appended to Users and Transactions_Users in the same position)
      A job title describes the person; their RACI role is set per group in Groups_Members.

    ACE.Users_Manage
      'ADD'         @inOrg, @inFirstName, @inLastName, @inEmail [, @inJobTitle] [, @inMiddleName] [, @inUserCode]
                    - email must look like an address and be unique within the organisation
                    - user code defaults to the initials, made unique within the organisation (e.g. BJ, BJ2)
      'UPDATE'      @inOrg, @inUser [, @inFirstName] [, @inMiddleName] [, @inLastName] [, @inEmail] [, @inJobTitle]
                    - NULL keeps the current value; @inMiddleName / @inJobTitle = '' clears them
      'DEACTIVATE'  @inOrg, @inUser   status Inactive: drops out of task lists, keeps history and group roles
      'ACTIVATE'    @inOrg, @inUser
        @inUser = UsersID or email address. Every command returns the user's row from ACE.Users_View.
      Logins and passwords are not handled here - they belong to the security work (hashed passwords).

    Views:
      ACE.Users_View                one row per user: name, job title, status, and their groups with RACI role
      ACE.Groups_Members_View       gains JobTitle and UserStatus
      ACE.Workbooks_User_Tasks_View gains JobTitle; only active users are listed
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF COL_LENGTH('ACE.Users', 'uJobTitle') IS NULL
    ALTER TABLE ACE.Users ADD uJobTitle varchar(100) NULL;
IF COL_LENGTH('ACE.Transactions_Users', 'uJobTitle') IS NULL
    ALTER TABLE ACE.Transactions_Users ADD uJobTitle varchar(100) NULL;
GO

---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW ACE.Groups_Members_View
as
select      Organisation    =   o.oName,
            g.OrganisationsID,
            g.GroupsID,
            GroupName       =   g.gName,
            m.UsersID,
            MemberName      =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            u.uEmailAddress,
            RACI            =   m.gmRACI,
            RACIRole        =   case m.gmRACI when 'R' then 'Responsible' when 'A' then 'Accountable'
                                              when 'C' then 'Consulted'   when 'I' then 'Informed' end,
            RACIOrder       =   charindex(m.gmRACI, 'RACI'),
            JobTitle        =   u.uJobTitle,
            UserStatus      =   ks.kName
from        ACE.Groups          g
join        ACE.Organisations   o   on  o.OrganisationsID = g.OrganisationsID
join        ACE.Groups_Members  m   on  m.GroupsID = g.GroupsID
join        ACE.Users           u   on  u.UsersID = m.UsersID
left join   ACE.Keywords        ks  on  ks.KeywordsID = u.StatusID
GO

CREATE OR ALTER VIEW ACE.Users_View
as
select      Organisation    =   o.oName,
            u.OrganisationsID,
            u.UsersID,
            FullName        =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            u.uFirstName,
            u.uMiddleName,
            u.uLastName,
            JobTitle        =   u.uJobTitle,
            Email           =   u.uEmailAddress,
            UserCode        =   u.uUserCode,
            Status          =   ks.kName,
            Groups          =   ( select string_agg(m.GroupName + ' (' + m.RACI + ')', ', ') within group (order by m.GroupName)
                                  from ACE.Groups_Members_View m where m.UsersID = u.UsersID )
from        ACE.Users           u
join        ACE.Organisations   o   on  o.OrganisationsID = u.OrganisationsID
left join   ACE.Keywords        ks  on  ks.KeywordsID = u.StatusID
GO

CREATE OR ALTER VIEW ACE.Workbooks_User_Tasks_View
as
select      m.UsersID,
            m.MemberName,
            m.JobTitle,
            m.uEmailAddress,
            m.RACI,
            m.RACIRole,
            m.GroupName,
            w.WorkbooksID,
            w.WorkBookName,
            Organisation        =   m.Organisation,
            w.DueDate,
            a.Workbooks_AssignmentsID,
            QuestionOrder       =   a.pbqQNumber,
            Reference           =   a.pbqQReference,
            Section             =   a.pbqSection,
            Title               =   a.pbqSubSection,
            QuestionPlain       =   a.pbqQuestionPlain,
            Answer              =   a.ChoiceAnswer,
            IsAnswered          =   cast(case when a.PlayBooks_Collection_Questions_ResponsesID is null then 0 else 1 end as bit)
from        ACE.Workbooks_Assignments   a
join        ACE.Workbooks               w   on  w.WorkbooksID = a.WorkbooksID
join        ACE.Groups_Members_View     m   on  m.GroupsID = a.GroupsID
where       m.UserStatus = 'Active'
GO

---------------------------------------------------------------------------------------------- procedure
CREATE OR ALTER PROCEDURE ACE.Users_Manage (
        @inCmd          varchar(20),            -- ADD | UPDATE | DEACTIVATE | ACTIVATE
        @inOrg          varchar(100),           -- OrganisationsID or '/Name'
        @inUser         varchar(60)   = null,   -- UsersID or email (UPDATE / DEACTIVATE / ACTIVATE)
        @inFirstName    varchar(30)   = null,
        @inMiddleName   varchar(30)   = null,
        @inLastName     varchar(30)   = null,
        @inEmail        varchar(60)   = null,
        @inJobTitle     varchar(100)  = null,
        @inUserCode     varchar(30)   = null,
        @inBy           varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Users_Manage 'ADD', '/ACEDemo', @inFirstName = 'Billy', @inLastName = 'Jones',
                                 @inEmail = 'billy.jones@acedemo.example', @inJobTitle = 'Chief Financial Officer'
    exec ACE.Users_Manage 'UPDATE', '/ACEDemo', @inUser = 'billy.jones@acedemo.example', @inJobTitle = 'Finance Director'
    exec ACE.Users_Manage 'DEACTIVATE', '/ACEDemo', @inUser = 'billy.jones@acedemo.example'
    select * from ACE.Users_View where Organisation = 'ACEDemo'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release

set nocount on
set xact_abort on

declare     @OrgID      varchar(20)     =   ACE.GETOrganisationID('GETID', @inOrg),
            @UserID     nvarchar(20),
            @Code       varchar(30),
            @n          int             =   1,
            @Now        datetime        =   getdate()

if @inCmd not in ('ADD', 'UPDATE', 'DEACTIVATE', 'ACTIVATE') BEGIN
    raiserror('Unknown command %s - use ADD, UPDATE, DEACTIVATE or ACTIVATE.', 16, 1, @inCmd); return 1;
END
if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END

select  @inFirstName  = nullif(trim(@inFirstName), ''),
        @inLastName   = nullif(trim(@inLastName),  ''),
        @inEmail      = lower(nullif(trim(@inEmail), '')),
        @inMiddleName = trim(@inMiddleName),
        @inJobTitle   = trim(@inJobTitle),
        @inUserCode   = upper(nullif(trim(@inUserCode), ''))

if @inEmail is not null and ( @inEmail not like '%_@_%._%' or @inEmail like '% %' or @inEmail like '%@%@%' ) BEGIN
    raiserror('"%s" is not a valid email address.', 16, 1, @inEmail); return 1;
END

if @inCmd <> 'ADD' BEGIN
    select  @UserID = UsersID
    from    ACE.Users
    where   OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = lower(trim(@inUser)) )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
END

---------------------------------------------------------------------------------------------- ADD
if @inCmd = 'ADD' BEGIN
    if @inFirstName is null or @inLastName is null or @inEmail is null BEGIN
        raiserror('ADD needs @inFirstName, @inLastName and @inEmail.', 16, 1); return 1;
    END
    if exists (select 1 from ACE.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail) BEGIN
        raiserror('%s is already a user in this organisation.', 16, 1, @inEmail); return 1;
    END

    if @inUserCode is not null BEGIN
        if exists (select 1 from ACE.Users where OrganisationsID = @OrgID and uUserCode = @inUserCode) BEGIN
            raiserror('User code %s is already used in this organisation.', 16, 1, @inUserCode); return 1;
        END
        set @Code = @inUserCode
    END
    ELSE BEGIN
        set @Code = upper(left(@inFirstName, 1) + isnull(left(nullif(@inMiddleName, ''), 1), '') + left(@inLastName, 1))
        while exists (select 1 from ACE.Users where OrganisationsID = @OrgID
                      and uUserCode = @Code + case when @n = 1 then '' else cast(@n as varchar(10)) end)
            set @n += 1
        set @Code = @Code + case when @n = 1 then '' else cast(@n as varchar(10)) end
    END

    insert into ACE.Users (StatusID, OrganisationsID, uFirstName, uMiddleName, uLastName, uUserCode, uEmailAddress,
                           uFullName, uJobTitle, Created, CreatedBy)
    values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @OrgID, @inFirstName, nullif(@inMiddleName, ''), @inLastName,
            @Code, @inEmail,
            @inFirstName + isnull(' ' + nullif(@inMiddleName, ''), '') + ' ' + @inLastName,
            nullif(@inJobTitle, ''), @Now, @inBy)

    select @UserID = UsersID from ACE.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail
END

---------------------------------------------------------------------------------------------- UPDATE
else if @inCmd = 'UPDATE' BEGIN
    if @inEmail is not null and exists (select 1 from ACE.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail and UsersID <> @UserID) BEGIN
        raiserror('%s is already a user in this organisation.', 16, 1, @inEmail); return 1;
    END

    update  ACE.Users
    set     uFirstName      =   coalesce(@inFirstName, uFirstName),
            uMiddleName     =   case when @inMiddleName is null then uMiddleName else nullif(@inMiddleName, '') end,
            uLastName       =   coalesce(@inLastName, uLastName),
            uEmailAddress   =   coalesce(@inEmail, uEmailAddress),
            uJobTitle       =   case when @inJobTitle is null then uJobTitle else nullif(@inJobTitle, '') end,
            Modified        =   @Now,
            ModifiedBy      =   @inBy
    where   UsersID = @UserID

    update  ACE.Users
    set     uFullName = uFirstName + isnull(' ' + uMiddleName, '') + ' ' + uLastName
    where   UsersID = @UserID
    and     isnull(uFullName, '') <> uFirstName + isnull(' ' + uMiddleName, '') + ' ' + uLastName
END

---------------------------------------------------------------------------------------------- DEACTIVATE / ACTIVATE
else if @inCmd in ('DEACTIVATE', 'ACTIVATE') BEGIN
    update  ACE.Users
    set     StatusID    =   ACE.GETKeywordID('GETID', '/System', 'RecordState', case @inCmd when 'ACTIVATE' then 'Active' else 'Inactive' end),
            Modified    =   @Now,
            ModifiedBy  =   @inBy
    where   UsersID = @UserID
END

else BEGIN
    raiserror('Unknown command %s - use ADD, UPDATE, DEACTIVATE or ACTIVATE.', 16, 1, @inCmd); return 1;
END

select * from ACE.Users_View where UsersID = @UserID
return 0
GO
