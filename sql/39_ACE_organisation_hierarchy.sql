/*  39_ACE_organisation_hierarchy.sql  (release 6.11.2.001)

    Organisations form trees: ParentOrganisationsID = the organisation this one reports into, any depth.
        AthenaCE (Admin)                    The Firm Ltd (Customer)          <- top of a tree = an AthenaCE client
         └─ ACE-DemoClient (Customer)        └─ TF-DemoClient (Customer)     <- below = that client's client, or a division
                                                 └─ ... any depth
    1. ACE.Org_Descendants(@OrgID)   the organisation and everything below it (Depth 0 = itself)
       ACE.Organisations_Tree_View   each organisation's Level, Path ("The Firm Ltd > TF-DemoClient"), and Account = the
                                     organisation at the top of its tree; children, descendants
    2. Loop guard: an organisation can never become its own ancestor (trigger, as well as Organisations_Manage SETPARENT).
    3. Access: an Org Admin of an organisation gets Full access to everything below it (GetAccessLevel v1.1); they appear
       in the person's organisation list (User_Access_View v1.1), so they can switch into them. Other users only see their
       own organisation. Partner grants are unchanged.
    4. Portal views: Portal_Organisations_Tree (the organisations the signed-in person can work in, as a tree) and
       Portal_Org_Rollup (report summary for every workbook in the session's organisation and below; the organisation's
       own workbooks only, for people who are not Org Admins).
    Safe to run again.
*/
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- 1. tree
CREATE OR ALTER FUNCTION ACE.Org_Descendants (@inOrganisationsID nvarchar(20))
RETURNS TABLE
AS
--[Version 1.0  02/11/26  Rab / Claude  the organisation and everything below it
RETURN
    WITH t AS (
        SELECT OrganisationsID, Depth = 0 FROM ACE.Organisations WHERE OrganisationsID = @inOrganisationsID
        UNION ALL
        SELECT o.OrganisationsID, t.Depth + 1 FROM ACE.Organisations o JOIN t ON o.ParentOrganisationsID = t.OrganisationsID
        WHERE  t.Depth < 50
    )
    SELECT OrganisationsID, Depth FROM t;
GO

CREATE OR ALTER VIEW ACE.Organisations_Tree_View
as
with chain as (
    -- every organisation with each of its ancestors (Up 0 = itself)
    select  o.OrganisationsID, AncestorID = o.OrganisationsID, ParentID = o.ParentOrganisationsID, Up = 0
    from    ACE.Organisations o
    union all
    select  c.OrganisationsID, p.OrganisationsID, p.ParentOrganisationsID, c.Up + 1
    from    chain c join ACE.Organisations p on p.OrganisationsID = c.ParentID
    where   c.Up < 50
),
lvl as (select OrganisationsID, Level = max(Up) from chain group by OrganisationsID)
select      o.OrganisationsID,
            Organisation        =   o.oName,
            LoginCode           =   o.oLoginCode,
            OrgType             =   kt.kName,
            o.ParentOrganisationsID,
            ReportsInto         =   p.oName,
            Level               =   l.Level,
            TopOrganisationsID  =   (select c.AncestorID from chain c where c.OrganisationsID = o.OrganisationsID and c.Up = l.Level),
            AccountOrganisationsID = (select c.AncestorID from chain c where c.OrganisationsID = o.OrganisationsID and c.Up = l.Level),
            Account             =   (select a.oName from chain c join ACE.Organisations a on a.OrganisationsID = c.AncestorID
                                     where c.OrganisationsID = o.OrganisationsID and c.Up = l.Level),
            Path                =   (select string_agg(a.oName, ' > ') within group (order by c.Up desc)
                                     from chain c join ACE.Organisations a on a.OrganisationsID = c.AncestorID
                                     where c.OrganisationsID = o.OrganisationsID),
            Children            =   (select count(*) from ACE.Organisations x where x.ParentOrganisationsID = o.OrganisationsID),
            Descendants         =   (select count(*) - 1 from ACE.Org_Descendants(o.OrganisationsID)),
            Users               =   (select count(*) from ACE.Users u where u.OrganisationsID = o.OrganisationsID)
from        ACE.Organisations o
join        lvl l on l.OrganisationsID = o.OrganisationsID
left join   ACE.Organisations p  on p.OrganisationsID = o.ParentOrganisationsID
left join   ACE.Keywords      kt on kt.KeywordsID = o.oTypeID
GO

---------------------------------------------------------------------------------------------- 2. loop guard
CREATE OR ALTER TRIGGER ACE.Organisations_NoLoop ON ACE.Organisations
AFTER INSERT, UPDATE
AS
--[Purpose : an organisation can never report into itself, directly or further up
--[Version 1.0  02/11/26  Rab / Claude
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(ParentOrganisationsID) RETURN;
    DECLARE @Loops int;
    WITH up AS (
        SELECT Start = i.OrganisationsID, Anc = i.ParentOrganisationsID, Steps = 1 FROM inserted i WHERE i.ParentOrganisationsID IS NOT NULL
        UNION ALL
        SELECT up.Start, o.ParentOrganisationsID, up.Steps + 1
        FROM   up JOIN ACE.Organisations o ON o.OrganisationsID = up.Anc
        WHERE  o.ParentOrganisationsID IS NOT NULL AND up.Steps < 60 AND up.Anc <> up.Start
    )
    SELECT @Loops = COUNT(*) FROM up WHERE Anc = Start OR Steps >= 60;
    IF @Loops > 0 BEGIN
        RAISERROR('An organisation cannot report into itself or into one of the organisations below it.', 16, 1);
        ROLLBACK TRANSACTION;
    END
END
GO

---------------------------------------------------------------------------------------------- 3. access
CREATE OR ALTER FUNCTION ACE.GetAccessLevel (@inUsersID nvarchar(20), @inOrganisationsID nvarchar(20))
RETURNS varchar(10)
AS
--[Owner Rtisan Ltd
--[Name     : ACE.GetAccessLevel
--[Purpose  : what a user may do in an organisation: Own (their organisation), Full (an organisation below theirs, for
--[           their Org Admins; or a Full partner grant), ReadOnly (partner grant), NULL (nothing)
--[Version 1.1  02/11/26  Rab / Claude  Org Admins have Full access to every organisation below their own
BEGIN
    DECLARE @UserOrg nvarchar(20), @Role varchar(50), @Level varchar(10);

    SELECT  @UserOrg = u.OrganisationsID, @Role = r.kName
    FROM    ACE.Users u JOIN ACE.Keywords k ON k.KeywordsID = u.StatusID
    LEFT JOIN ACE.Keywords r ON r.KeywordsID = u.uRoleID
    WHERE   u.UsersID = @inUsersID AND k.kName = 'Active';
    IF @UserOrg IS NULL RETURN NULL;                      -- unknown or inactive user
    IF @UserOrg = @inOrganisationsID RETURN 'Own';

    -- the organisation reports into the user's organisation (at any depth)
    IF @Role IN ('OrgAdmin', 'PortalAdmin')
       AND EXISTS (SELECT 1 FROM ACE.Org_Descendants(@UserOrg) d WHERE d.OrganisationsID = @inOrganisationsID AND d.Depth > 0)
        RETURN 'Full';

    SELECT  TOP 1 @Level = pa.paLevel
    FROM    ACE.Partner_Access pa
    JOIN    ACE.Keywords k        ON k.KeywordsID = pa.StatusID AND k.kName = 'Active'
    JOIN    ACE.Organisations c   ON c.OrganisationsID = pa.ClientOrganisationsID
    WHERE   pa.UsersID = @inUsersID
    AND     pa.ClientOrganisationsID = @inOrganisationsID
    AND     pa.paRevokedDate IS NULL
    AND     (pa.paExpires IS NULL OR pa.paExpires > GETDATE())
    AND     c.ParentOrganisationsID = @UserOrg            -- still a client of the user's organisation
    ORDER   BY CASE pa.paLevel WHEN 'Full' THEN 0 ELSE 1 END;

    RETURN @Level;
END
GO

CREATE OR ALTER VIEW ACE.User_Access_View
as
--  every organisation a user can work in: their own, those below it (Org Admins), and partner grants
select      u.UsersID,
            UserName            =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            UserID              =   u.uLoginAccount,
            HomeOrganisation    =   ho.oName,
            o.OrganisationsID,
            Organisation        =   o.oName,
            LoginCode           =   o.oLoginCode,
            AccessLevel         =   ACE.GetAccessLevel(u.UsersID, o.OrganisationsID),
            Via                 =   case when o.OrganisationsID = u.OrganisationsID then 'Own organisation'
                                         when exists (select 1 from ACE.Org_Descendants(u.OrganisationsID) d where d.OrganisationsID = o.OrganisationsID)
                                              then 'Reports into ' + ho.oName
                                         else 'Partner grant' end,
            Expires             =   ( select min(pa.paExpires) from ACE.Partner_Access pa
                                      where pa.UsersID = u.UsersID and pa.ClientOrganisationsID = o.OrganisationsID
                                      and pa.paRevokedDate is null )
from        ACE.Users           u
join        ACE.Organisations   ho  on  ho.OrganisationsID = u.OrganisationsID
join        ACE.Organisations   o   on  o.OrganisationsID in (select d.OrganisationsID from ACE.Org_Descendants(u.OrganisationsID) d)
                                    or  o.OrganisationsID in (select pa.ClientOrganisationsID from ACE.Partner_Access pa where pa.UsersID = u.UsersID)
where       ACE.GetAccessLevel(u.UsersID, o.OrganisationsID) is not null
GO

---------------------------------------------------------------------------------------------- 4. portal views
-- the organisations the signed-in person can work in (all of them for a Portal Admin), as a tree
CREATE OR ALTER VIEW ACE.Portal_Organisations_Tree
as
select      t.*,
            AccessLevel = case when cast(SESSION_CONTEXT(N'ACE.RealRole') as varchar(50)) = 'PortalAdmin' then 'Full' else a.AccessLevel end,
            Via         = case when cast(SESSION_CONTEXT(N'ACE.RealRole') as varchar(50)) = 'PortalAdmin' then 'Portal Admin' else a.Via end
from        ACE.Organisations_Tree_View t
left join   ACE.User_Access_View a on a.OrganisationsID = t.OrganisationsID
                                   and a.UsersID = cast(SESSION_CONTEXT(N'ACE.RealUsersID') as nvarchar(20))
where       SESSION_CONTEXT(N'ACE.OrgID') is not null
and         t.Organisation <> 'System'
and         (cast(SESSION_CONTEXT(N'ACE.RealRole') as varchar(50)) = 'PortalAdmin' or a.UsersID is not null)
GO

-- report summaries for the session's organisation and everything below it (Org Admins), or its own workbooks only
CREATE OR ALTER VIEW ACE.Portal_Org_Rollup
as
select      t.Level, t.Path, t.ReportsInto, s.*
from        ACE.Workbooks_Report_Summary_View s
join        ACE.Organisations_Tree_View t on t.OrganisationsID = s.OrganisationsID
join        ACE.Org_Descendants(cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20))) d on d.OrganisationsID = s.OrganisationsID
where       d.Depth = 0
or          cast(SESSION_CONTEXT(N'ACE.Role') as varchar(50)) in ('OrgAdmin', 'PortalAdmin')
or          cast(SESSION_CONTEXT(N'ACE.Level') as varchar(10)) = 'Full'
GO
