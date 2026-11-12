/*  34_ACE_branding_persona_question_views.sql

    1. Branding
       - Organisations.oLogoPath: the organisation's logo (a URL / blob path); ACE.Organisations_SetLogo (Org Admin)
       - keywords Branding / ProductName 'Athena-CE', Tagline 'Where Checklists Become Workflows.',
         DefaultLogo (shown when the organisation has no logo of its own)

    2. Persona: an Org Admin (own organisation, or Full partner access) or a Portal Admin can see the portal as one of
       their users. A persona is VIEW ONLY: every change is refused while it is on.
         EXEC ACE.Session_StartPersona @token, 'OURC', 'amorgan'
         EXEC ACE.Session_Resume       @token [, @inShowAll = 1]   -- per request: 0 = as the persona, 1 = the admin's own view
         EXEC ACE.Session_EndPersona   @token
       Rules: no persona of yourself or of a higher role (User < OrgAdmin < PortalAdmin); the target must be active.
       Start and end are logged in Logins_AuditTrail. "Show all" (a per-screen toggle in the portal) drops the persona's
       filters for that request: the admin sees the persona's organisation as themselves, and may make changes as themselves.

    3. ACE.Portal_Header - everything the header and footer show: product name, tagline, logo, the ACTIVE identity
       (persona or self) and the SIGNED-IN identity.

    4. Question views for the playbook / collection screens (split view: questions on the left, the selected question's
       answers, categories and RACI on the right):
         Collection_Questions_View, Collection_Question_Responses_View  (+ Portal_ versions: session organisation)
         Library_Questions_View,    Library_Question_Responses_View     (+ Portal_ versions: the publisher, organisations
                                                                          holding a copy, and anyone for free published playbooks)
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. branding
IF COL_LENGTH('ACE.Organisations', 'oLogoPath') IS NULL              ALTER TABLE ACE.Organisations ADD oLogoPath varchar(500) NULL;
IF COL_LENGTH('ACE.Transactions_Organisations', 'oLogoPath') IS NULL ALTER TABLE ACE.Transactions_Organisations ADD oLogoPath varchar(500) NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns b
           WHERE b.object_id = OBJECT_ID('ACE.Organisations')
           AND NOT EXISTS (SELECT 1 FROM sys.columns a WHERE a.object_id = OBJECT_ID('ACE.Transactions_Organisations')
                           AND a.name = b.name AND a.column_id = b.column_id + 3))
    RAISERROR('Transactions_Organisations no longer lines up with Organisations.', 16, 1);
GO

DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @SysOrg, @Active, 'Portal', 'Branding', k.kName, k.kValue, k.kOrder, GETDATE(), 'System'
FROM   (VALUES ('ProductName', 'Athena-CE',                          1),
               ('Tagline',     'Where Checklists Become Workflows.', 2),
               ('DefaultLogo', '/images/athena-ce-logo.svg',         3)) k (kName, kValue, kOrder)
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = 'Branding' AND x.kName = k.kName);
GO

CREATE OR ALTER PROCEDURE ACE.Organisations_SetLogo (
        @inOrg          varchar(81),            -- code, OrganisationsID or /Name
        @inLogoPath     varchar(500) = null,    -- URL or blob path of the uploaded image; NULL = back to the default logo
        @inBy           varchar(60)  = 'System'
)
as
--[Purpose : set or clear an organisation's logo
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Organisations_SetLogo', 'SET', ACE.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)

set nocount on
declare @Org nvarchar(20) = ACE.GETOrganisationID('GETID', @inOrg)
if @Org is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
if @inLogoPath is not null and @inLogoPath not like 'https://%' and @inLogoPath not like '/%' BEGIN
    raiserror('The logo must be an https:// address or a site path starting with /.', 16, 1); return 1;
END
update ACE.Organisations set oLogoPath = nullif(trim(@inLogoPath), ''), Modified = getdate(), ModifiedBy = left(@inBy, 20)
where  OrganisationsID = @Org
select OrganisationsID, Organisation = oName, LogoPath = oLogoPath from ACE.Organisations where OrganisationsID = @Org
return 0
GO

---------------------------------------------------------------------------------------------- 2. persona
IF COL_LENGTH('ACE.Sessions', 'PersonaUsersID') IS NULL
    ALTER TABLE ACE.Sessions ADD PersonaUsersID nvarchar(20) NULL, PersonaOrganisationsID nvarchar(20) NULL, PersonaStarted datetime NULL;
GO

-- Session_Check v1.1: everything except read-only ('Any') commands is refused while a persona is on
CREATE OR ALTER FUNCTION ACE.Session_Check (@inProc sysname, @inCmd varchar(30), @inTarget nvarchar(20), @inTarget2 nvarchar(20))
RETURNS varchar(400)
AS
--[Purpose : NULL when the portal session may run this command on this organisation's data, else the reason it may not.
--[           Always NULL for non-portal callers (scripts, SSMS, the rebuild).
--[Version 1.1  01/11/26  Rab / Claude  a persona is view-only
--[Version 1.2  11/11/26  Rab / Claude  while Risk_Manage LOG runs (it has checked Write access), it may copy the Risk Register
--[                                     playbook into the session's own organisation and start the risk's workbook
BEGIN
    IF ACE.Session_IsPortal() = 0 RETURN NULL;

    DECLARE @Req varchar(20);
    SELECT  TOP 1 @Req = Requirement FROM ACE.Security_Permissions
    WHERE   ProcName = @inProc AND Command IN (@inCmd, '*')
    ORDER   BY CASE WHEN Command = @inCmd THEN 0 ELSE 1 END;
    SET @Req = ISNULL(@Req, 'Deny');

    IF @Req = 'Public' RETURN NULL;
    IF @Req = 'Deny'   RETURN CONCAT(@inProc, ' ', @inCmd, ' is not available from the portal.');

    DECLARE @Org   nvarchar(20) = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20)),
            @Level varchar(10)  = CAST(SESSION_CONTEXT(N'ACE.Level') AS varchar(10)),
            @Role  varchar(50)  = CAST(SESSION_CONTEXT(N'ACE.Role')  AS varchar(50));

    IF @Org IS NULL RETURN 'Please sign in.';
    IF ISNULL(CAST(SESSION_CONTEXT(N'ACE.Persona') AS int), 0) = 1 AND @Req <> 'Any'
        RETURN 'You are viewing as another user, so changes are switched off. Turn on "Show all" or end the persona to make changes.';
    IF @Req = 'PortalAdmin' RETURN CASE WHEN @Role = 'PortalAdmin' THEN NULL ELSE 'Only a Portal Admin can do this.' END;
    IF (@inTarget IS NOT NULL OR @inTarget2 IS NOT NULL) AND @Org NOT IN (ISNULL(@inTarget, ''), ISNULL(@inTarget2, ''))
        RETURN 'That belongs to another organisation.';
    IF @Req = 'Any' RETURN NULL;
    IF @Level = 'ReadOnly' RETURN 'Your access to this organisation is read-only.';
    IF @Req = 'Write' RETURN NULL;
    IF @Level = 'Full' OR @Role IN ('OrgAdmin', 'PortalAdmin') RETURN NULL;
    IF CAST(SESSION_CONTEXT(N'ACE.RiskLog') AS nvarchar(20)) = @Org
       AND @inProc = 'Playbooks_Library_Catalog_Manage' AND @inCmd IN ('CopyL2C', 'CopyC2W') RETURN NULL;
    RETURN 'Only an Org Admin can do this.';
END
GO

-- marking a notification read is a change, so it is not allowed as a persona
UPDATE ACE.Security_Permissions SET Requirement = 'Write', Modified = GETDATE(), ModifiedBy = 'Setup'
WHERE  ProcName = 'Library_Store_Manage' AND Command = 'NOTIFICATION' AND Requirement = 'Any';
MERGE ACE.Security_Permissions AS t
USING (VALUES ('Organisations_SetLogo', 'SET', 'OrgAdmin', 'organisation logo')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO

CREATE OR ALTER PROCEDURE ACE.Session_Resume (@inToken varchar(64) = null, @inShowAll bit = 0)
as
--[Purpose : call at the start of every portal request. Marks the connection as the portal and, for a valid Active
--[          session, loads the user, role, active organisation and access level into SESSION_CONTEXT.
--[          With a persona on, the context is the persona's (view-only) unless @inShowAll = 1.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    persona (ACE.Persona, ACE.Real* keys) and @inShowAll
set nocount on
declare @SessionID bigint, @UsersID nvarchar(20), @OrgID nvarchar(20), @Level varchar(10), @LastSeen datetime,
        @Expires datetime, @Stage varchar(20), @Idle int, @Now datetime = getdate(),
        @HomeOrg nvarchar(20), @PUsers nvarchar(20), @POrg nvarchar(20), @RealUsersID nvarchar(20), @RealUserID nvarchar(60),
        @RealRole varchar(50), @IsPersona bit = 0, @ShowAll bit = 0

exec sp_set_session_context N'ACE.Portal',      1
exec sp_set_session_context N'ACE.UsersID',     null
exec sp_set_session_context N'ACE.UserID',      null
exec sp_set_session_context N'ACE.OrgID',       null
exec sp_set_session_context N'ACE.OrgName',     null
exec sp_set_session_context N'ACE.Level',       null
exec sp_set_session_context N'ACE.Role',        null
exec sp_set_session_context N'ACE.Persona',     null
exec sp_set_session_context N'ACE.ShowAll',     null
exec sp_set_session_context N'ACE.RealUsersID', null
exec sp_set_session_context N'ACE.RealUserID',  null
exec sp_set_session_context N'ACE.RealRole',    null
exec sp_set_session_context N'ACE.RealOrgID',   null

if @inToken is null return 0

select  @SessionID = ID, @UsersID = UsersID, @OrgID = ActiveOrganisationsID, @Level = AccessLevel,
        @LastSeen = sLastSeen, @Expires = sExpires, @Stage = sStage
from    ACE.Sessions
where   TokenHash = hashbytes('SHA2_256', @inToken) and sEnded is null
if @SessionID is null return 0

select  @Idle = isnull(cast(kSelectedValue as int), 30) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionIdleMinutes'

if @Expires <= @Now or dateadd(minute, isnull(@Idle, 30), @LastSeen) <= @Now BEGIN
    update ACE.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'Timed out' where ID = @SessionID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
    select @Now, 'Session_Resume', l.LoginAccount, 'SessionTimedOut', 'Sessions', s.SessionsID
    from   ACE.Sessions s join ACE.Logins l on l.LoginsID = s.LoginsID where s.ID = @SessionID
    return 0
END
if @Stage <> 'Active' return 0

-- the user must still be active, and a partner grant must still be valid
if not exists (select 1 from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.StatusID where u.UsersID = @UsersID and k.kName = 'Active') BEGIN
    update ACE.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'User inactive' where ID = @SessionID
    return 0
END
if @Level in ('Full', 'ReadOnly') and not exists (select 1 from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.uRoleID
                                                  where u.UsersID = @UsersID and k.kName = 'PortalAdmin') BEGIN
    set @Level = ACE.GetAccessLevel(@UsersID, @OrgID)
    if @Level is null BEGIN
        update ACE.Sessions set ActiveOrganisationsID = OrganisationsID, AccessLevel = 'Own' where ID = @SessionID
        select @OrgID = OrganisationsID, @Level = 'Own' from ACE.Sessions where ID = @SessionID
    END
    else if @Level <> (select AccessLevel from ACE.Sessions where ID = @SessionID)
        update ACE.Sessions set AccessLevel = @Level where ID = @SessionID
END

if datediff(second, @LastSeen, @Now) >= 60 update ACE.Sessions set sLastSeen = @Now where ID = @SessionID

-- the signed-in identity
select  @HomeOrg = OrganisationsID, @PUsers = PersonaUsersID, @POrg = PersonaOrganisationsID from ACE.Sessions where ID = @SessionID
select  @RealUsersID = u.UsersID, @RealUserID = u.uLoginAccount, @RealRole = k.kName
from    ACE.Users u left join ACE.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID

-- persona: ends itself if the persona user has been deactivated
if @PUsers is not null and not exists (select 1 from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.StatusID
                                       where u.UsersID = @PUsers and k.kName = 'Active') BEGIN
    update ACE.Sessions set PersonaUsersID = null, PersonaOrganisationsID = null, PersonaStarted = null where ID = @SessionID
    set @PUsers = null
END
if @PUsers is not null BEGIN
    if isnull(@inShowAll, 0) = 0 BEGIN
        select @UsersID = @PUsers, @OrgID = @POrg, @Level = 'ReadOnly', @IsPersona = 1
    END
    ELSE BEGIN
        select @OrgID = @POrg, @ShowAll = 1,
               @Level = case when @RealRole = 'PortalAdmin' then 'Full' when @POrg = @HomeOrg then 'Own'
                             else isnull(ACE.GetAccessLevel(@RealUsersID, @POrg), 'ReadOnly') end
    END
END

declare @UserID nvarchar(60), @Role varchar(50), @OrgName varchar(80)
select  @UserID = u.uLoginAccount, @Role = k.kName from ACE.Users u left join ACE.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID
select  @OrgName = oName from ACE.Organisations where OrganisationsID = @OrgID

exec sp_set_session_context N'ACE.UsersID',     @UsersID
exec sp_set_session_context N'ACE.UserID',      @UserID
exec sp_set_session_context N'ACE.OrgID',       @OrgID
exec sp_set_session_context N'ACE.OrgName',     @OrgName
exec sp_set_session_context N'ACE.Level',       @Level
exec sp_set_session_context N'ACE.Role',        @Role
exec sp_set_session_context N'ACE.Persona',     @IsPersona
exec sp_set_session_context N'ACE.ShowAll',     @ShowAll
exec sp_set_session_context N'ACE.RealUsersID', @RealUsersID
exec sp_set_session_context N'ACE.RealUserID',  @RealUserID
exec sp_set_session_context N'ACE.RealRole',    @RealRole
exec sp_set_session_context N'ACE.RealOrgID',   @HomeOrg

select  UsersID = @UsersID, UserID = @UserID, Role = @Role, OrganisationsID = @OrgID, Organisation = @OrgName,
        AccessLevel = @Level, SessionExpires = @Expires, IsPersona = @IsPersona, ShowAll = @ShowAll,
        SignedInUserID = @RealUserID, SignedInRole = @RealRole, PersonaAvailable = cast(case when @PUsers is null then 0 else 1 end as bit)
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_StartPersona (
        @inToken        varchar(64),
        @inOrg          varchar(81),            -- the persona's organisation (code, ID or /Name)
        @inUserID       nvarchar(60)            -- the persona's user ID
)
as
--[Purpose : see the portal as another user (view-only). Org Admin: own organisation, or with Full partner access;
--[          Portal Admin: anyone. Never yourself or someone with a higher role.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SessionID bigint, @Admin nvarchar(20), @AdminHome nvarchar(20), @AdminRole varchar(50), @Account nvarchar(60),
        @TOrg nvarchar(20), @TUser nvarchar(20), @TRole varchar(50), @TName varchar(200), @Now datetime = getdate()

exec sp_set_session_context N'ACE.Portal', 1
select  @SessionID = s.ID, @Admin = s.UsersID, @AdminHome = s.OrganisationsID, @Account = l.LoginAccount
from    ACE.Sessions s join ACE.Logins l on l.LoginsID = s.LoginsID
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'Active' and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
select @AdminRole = k.kName from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @Admin

set @TOrg = ACE.GETOrganisationID('GETID', @inOrg)
select  @TUser = u.UsersID, @TRole = isnull(k.kName, 'User'), @TName = concat(u.uFirstName, ' ', u.uLastName)
from    ACE.Users u
join    ACE.Keywords st on st.KeywordsID = u.StatusID and st.kName = 'Active'
left join ACE.Keywords k on k.KeywordsID = u.uRoleID
where   u.OrganisationsID = @TOrg and u.uLoginAccount = lower(trim(@inUserID))
if @TUser is null BEGIN raiserror('No active user %s in that organisation.', 16, 1, @inUserID); return 1; END
if @TUser = @Admin BEGIN raiserror('That is you.', 16, 1); return 1; END

if not (   @AdminRole = 'PortalAdmin'
        or (@AdminRole = 'OrgAdmin' and @TOrg = @AdminHome)
        or ACE.GetAccessLevel(@Admin, @TOrg) = 'Full' ) BEGIN
    raiserror('You can only take on the persona of users in organisations you administer.', 16, 1); return 1;
END
if (case @TRole when 'PortalAdmin' then 3 when 'OrgAdmin' then 2 else 1 end)
 > (case @AdminRole when 'PortalAdmin' then 3 when 'OrgAdmin' then 2 else 1 end) BEGIN
    raiserror('You cannot take on the persona of someone with a higher role.', 16, 1); return 1;
END

update ACE.Sessions set PersonaUsersID = @TUser, PersonaOrganisationsID = @TOrg, PersonaStarted = @Now where ID = @SessionID
insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
select @Now, 'Session_StartPersona', @Account, 'PersonaStarted', 'Users', @TUser, concat(@TName, ' (', lower(trim(@inUserID)), ') - ', oName)
from   ACE.Organisations where OrganisationsID = @TOrg

select PersonaUserID = lower(trim(@inUserID)), PersonaName = @TName, PersonaRole = @TRole,
       Organisation = (select oName from ACE.Organisations where OrganisationsID = @TOrg)
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_EndPersona (@inToken varchar(64))
as
--[Purpose : back to being yourself
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SessionID bigint, @Account nvarchar(60), @PUsers nvarchar(20)
exec sp_set_session_context N'ACE.Portal', 1
select  @SessionID = s.ID, @Account = l.LoginAccount, @PUsers = s.PersonaUsersID
from    ACE.Sessions s join ACE.Logins l on l.LoginsID = s.LoginsID
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sEnded is null
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
if @PUsers is null return 0
update ACE.Sessions set PersonaUsersID = null, PersonaOrganisationsID = null, PersonaStarted = null where ID = @SessionID
insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
values (getdate(), 'Session_EndPersona', @Account, 'PersonaEnded', 'Users', @PUsers)
return 0
GO

---------------------------------------------------------------------------------------------- 3. header / footer
CREATE OR ALTER VIEW ACE.Portal_Header
as
--  one row; before sign-in only the branding is filled in
select      ProductName         =   (select top 1 kDescription from ACE.Keywords b where b.OrganisationsID = s.SysOrg and b.kCategoryName = 'Branding' and b.kName = 'ProductName'),
            Tagline             =   (select top 1 kDescription from ACE.Keywords b where b.OrganisationsID = s.SysOrg and b.kCategoryName = 'Branding' and b.kName = 'Tagline'),
            LogoPath            =   coalesce(nullif(ao.oLogoPath, ''),
                                             (select top 1 kDescription from ACE.Keywords b where b.OrganisationsID = s.SysOrg and b.kCategoryName = 'Branding' and b.kName = 'DefaultLogo')),
            ActiveUser          =   nullif(concat(au.uFirstName, ' ', au.uLastName), ' '),
            ActiveUserID        =   cast(SESSION_CONTEXT(N'ACE.UserID') as nvarchar(60)),
            ActiveOrganisation  =   ao.oName,
            ActiveRole          =   cast(SESSION_CONTEXT(N'ACE.Role') as varchar(50)),
            AccessLevel         =   cast(SESSION_CONTEXT(N'ACE.Level') as varchar(10)),
            SignedInUser        =   nullif(concat(ru.uFirstName, ' ', ru.uLastName), ' '),
            SignedInUserID      =   cast(SESSION_CONTEXT(N'ACE.RealUserID') as nvarchar(60)),
            SignedInOrganisation =  ho.oName,
            SignedInRole        =   cast(SESSION_CONTEXT(N'ACE.RealRole') as varchar(50)),
            IsPersona           =   cast(isnull(cast(SESSION_CONTEXT(N'ACE.Persona') as int), 0) as bit),
            ShowAll             =   cast(isnull(cast(SESSION_CONTEXT(N'ACE.ShowAll') as int), 0) as bit)
from        (select SysOrg = ACE.GETOrganisationID('GETID', '/System')) s
left join   ACE.Organisations ao on ao.OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID')       as nvarchar(20))
left join   ACE.Users         au on au.UsersID         = cast(SESSION_CONTEXT(N'ACE.UsersID')     as nvarchar(20))
left join   ACE.Users         ru on ru.UsersID         = cast(SESSION_CONTEXT(N'ACE.RealUsersID') as nvarchar(20))
left join   ACE.Organisations ho on ho.OrganisationsID = cast(SESSION_CONTEXT(N'ACE.RealOrgID')   as nvarchar(20))
GO

---------------------------------------------------------------------------------------------- 4. question views
CREATE OR ALTER VIEW ACE.Collection_Questions_View
as
select      c.OrganisationsID,
            q.Playbooks_CollectionID,
            CollectionTitle     =   coalesce(c.pbTitle, c.pbName),
            q.PlayBooks_Collection_QuestionsID,
            Section             =   q.pbqSection,
            SubSection          =   q.pbqSubSection,
            QuestionOrder       =   q.pbqQOrder,
            Reference           =   q.pbqQNumber,
            Question            =   q.pbqQuestion,
            QuestionPlain       =   q.pbqQuestionPlain,
            Guidance            =   q.pbqQuestionDescription,
            q.GroupsID,
            GroupName           =   coalesce(g.gName, q.pbqGroupName),
            Categories          =   (select string_agg(cat.pbqcCategoryName, ', ') from ACE.PlayBooks_Collection_Questions_Categories cat
                                     where cat.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID),
            Responsible         =   w.pbqwResponsible,
            Accountable         =   w.pbqwAccountable,
            Communicated        =   w.pbqwCommunicated,
            Informed            =   w.pbqwInformed,
            Answers             =   (select count(*) from ACE.PlayBooks_Collection_Questions_Responses r
                                     where r.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID),
            InclusionBasis      =   q.pbqInclusionBasis,
            InclusionJustification = q.pbqInclusionJustification
from        ACE.PlayBooks_Collection_Questions  q
join        ACE.Playbooks_Collection            c   on  c.Playbooks_CollectionID = q.Playbooks_CollectionID
left join   ACE.Groups                          g   on  g.GroupsID = q.GroupsID
outer apply (select top 1 * from ACE.PlayBooks_Collection_Questions_Workflows x
             where x.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID order by x.ID) w
GO

CREATE OR ALTER VIEW ACE.Collection_Question_Responses_View
as
select      c.OrganisationsID,
            q.Playbooks_CollectionID,
            r.PlayBooks_Collection_QuestionsID,
            r.PlayBooks_Collection_Questions_ResponsesID,
            AnswerOrder         =   r.pbqrOrder,
            Answer              =   r.pbqrResponse,
            Label               =   coalesce(nullif(k.kDescription, ''), r.pbqrResponse),
            Score               =   r.pbqrScore,
            RequiresDetail      =   cast(case when r.pbqrIsRequired = 'Yes' then 1 else 0 end as bit),
            r.pbqrKeywordsID,
            ResponseSet         =   replace(k.kCategoryName, 'ResponseSet_', '')
from        ACE.PlayBooks_Collection_Questions_Responses r
join        ACE.PlayBooks_Collection_Questions  q   on  q.PlayBooks_Collection_QuestionsID = r.PlayBooks_Collection_QuestionsID
join        ACE.Playbooks_Collection            c   on  c.Playbooks_CollectionID = q.Playbooks_CollectionID
left join   ACE.Keywords                        k   on  k.KeywordsID = r.pbqrKeywordsID
GO

CREATE OR ALTER VIEW ACE.Library_Questions_View
as
select      PublisherOrganisationsID = l.OrganisationsID,
            q.Playbooks_LibraryID,
            Playbook            =   l.pbName,
            Version             =   l.pbVersion,
            q.PlayBooks_Library_QuestionsID,
            Section             =   q.pbqSection,
            SubSection          =   q.pbqSubSection,
            QuestionOrder       =   q.pbqQOrder,
            Reference           =   q.pbqQNumber,
            Question            =   q.pbqQuestion,
            QuestionPlain       =   q.pbqQuestionPlain,
            Guidance            =   q.pbqQuestionDescription,
            DefaultGroup        =   q.pbqGroupName,
            Categories          =   (select string_agg(cat.pbqcCategoryName, ', ') from ACE.PlayBooks_Library_Questions_Categories cat
                                     where cat.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID),
            Responsible         =   w.pbqwResponsible,
            Accountable         =   w.pbqwAccountable,
            Communicated        =   w.pbqwCommunicated,
            Informed            =   w.pbqwInformed,
            Answers             =   (select count(*) from ACE.PlayBooks_Library_Questions_Responses r
                                     where r.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID)
from        ACE.PlayBooks_Library_Questions q
join        ACE.Playbooks_Library           l   on  l.Playbooks_LibraryID = q.Playbooks_LibraryID
outer apply (select top 1 * from ACE.PlayBooks_Library_Questions_Workflows x
             where x.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID order by x.ID) w
GO

CREATE OR ALTER VIEW ACE.Library_Question_Responses_View
as
select      PublisherOrganisationsID = l.OrganisationsID,
            q.Playbooks_LibraryID,
            r.PlayBooks_Library_QuestionsID,
            r.PlayBooks_Library_Questions_ResponsesID,
            AnswerOrder         =   r.pbqrOrder,
            Answer              =   r.pbqrResponse,
            Label               =   coalesce(nullif(k.kDescription, ''), r.pbqrResponse),
            Score               =   r.pbqrScore,
            RequiresDetail      =   cast(case when r.pbqrIsRequired = 'Yes' then 1 else 0 end as bit),
            r.pbqrKeywordsID,
            ResponseSet         =   replace(k.kCategoryName, 'ResponseSet_', '')
from        ACE.PlayBooks_Library_Questions_Responses r
join        ACE.PlayBooks_Library_Questions q   on  q.PlayBooks_Library_QuestionsID = r.PlayBooks_Library_QuestionsID
join        ACE.Playbooks_Library           l   on  l.Playbooks_LibraryID = q.Playbooks_LibraryID
left join   ACE.Keywords                    k   on  k.KeywordsID = r.pbqrKeywordsID
GO

CREATE OR ALTER VIEW ACE.Portal_Collection_Questions          as select * from ACE.Collection_Questions_View          where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Collection_Question_Responses as select * from ACE.Collection_Question_Responses_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO

-- a library playbook's content is shown to its publisher, to organisations holding a copy, and to anyone for a free
-- published playbook; a priced playbook's questions are not given away before it is bought
CREATE OR ALTER FUNCTION ACE.Library_CanSeeContent (@inLibraryID nvarchar(20))
RETURNS bit
AS
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    DECLARE @Org nvarchar(20) = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20));
    IF @Org IS NULL RETURN 0;
    IF EXISTS (SELECT 1 FROM ACE.Playbooks_Library WHERE Playbooks_LibraryID = @inLibraryID
               AND (OrganisationsID = @Org
                    OR (ISNULL(pbListingStatus, 'Published') = 'Published'
                        AND ISNULL(pbDownloadPrice, 0) = 0 AND ISNULL(pbExecutionPrice, 0) = 0 AND ISNULL(pbUpgradePrice, 0) = 0)))
        RETURN 1;
    IF EXISTS (SELECT 1 FROM ACE.Playbooks_Collection WHERE OrganisationsID = @Org AND Playbooks_LibraryID = @inLibraryID) RETURN 1;
    RETURN 0;
END
GO
CREATE OR ALTER VIEW ACE.Portal_Library_Questions          as select * from ACE.Library_Questions_View          where ACE.Library_CanSeeContent(Playbooks_LibraryID) = 1
GO
CREATE OR ALTER VIEW ACE.Portal_Library_Question_Responses as select * from ACE.Library_Question_Responses_View where ACE.Library_CanSeeContent(Playbooks_LibraryID) = 1
GO

-- the active user's own tasks (as a persona: that person's tasks)
CREATE OR ALTER VIEW ACE.Portal_My_Tasks as
select * from ACE.Workbooks_User_Tasks_View
where  UsersID = CAST(SESSION_CONTEXT(N'ACE.UsersID') AS nvarchar(20))
and    Organisation = CAST(SESSION_CONTEXT(N'ACE.OrgName') AS varchar(80))
GO
