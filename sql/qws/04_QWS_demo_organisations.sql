/*  04_QWS_demo_organisations.sql  (QwikWins demo: a Wayfinder, two client organisations and their people)

    The demo journey (docs/qwikwins-design.md):
      QWS_Admin             the platform; runs the Store (03)
      QwikWins Public Share      a Wayfinder organisation (QWSSHARE); Joe is its admin; authors and publishes the tea content
        QwikWins Public Community       a Community client of QwikWins Public Share (QWSPUBLIC): three Pathfinders in Subscribers
        Acme Cafes Ltd      a business Client of QwikWins Public Share (QWSACME): a manager and two staff in Subscribers
    Email addresses use the reserved .example domain, so nothing can ever be sent to them.
    Sign-ins are created without a password; temporary passwords are set separately and given privately.
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

IF QWS.GETOrganisationID('GETID', '/QwikWins Public Share') IS NULL
    EXEC QWS.Organisations_Manage 'ADD', @inName = 'QwikWins Public Share', @inType = 'Wayfinder', @inCode = 'QWSSHARE',
         @inNotes = 'The public sharing space: a Wayfinder organisation (admin Joe) that authors courses and tools and publishes them to the QwikWins Store.';
IF QWS.GETOrganisationID('GETID', '/QwikWins Public Community') IS NULL
    EXEC QWS.Organisations_Manage 'ADD', @inName = 'QwikWins Public Community', @inType = 'Community', @inParent = '/QwikWins Public Share', @inCode = 'QWSPUBLIC',
         @inNotes = 'The public community: individuals who register or are invited.';
IF QWS.GETOrganisationID('GETID', '/Acme Cafes Ltd') IS NULL
    EXEC QWS.Organisations_Manage 'ADD', @inName = 'Acme Cafes Ltd', @inType = 'Client', @inParent = '/QwikWins Public Share', @inCode = 'QWSACME',
         @inNotes = 'Demo business client: bought Joe''s tea course for its cafe staff.';
GO

DECLARE @people TABLE (Org varchar(80), Code varchar(20), First varchar(30), Last varchar(30), Email varchar(60), Job varchar(100), Role varchar(20), Subscriber bit);
INSERT @people VALUES
    ('QwikWins Public Share', 'QWSSHARE',  'Joe',   'Wayfinder', 'joe@jstuition.example',         'Wayfinder and founder', 'OrgAdmin', 0),
    ('QwikWins Public Community',    'QWSPUBLIC', 'Amy',   'Newbrew',   'amy.newbrew@jcommunity.example', 'Pathfinder',           'User',     1),
    ('QwikWins Public Community',    'QWSPUBLIC', 'Ben',   'Expert',    'ben.expert@jcommunity.example',  'Pathfinder',           'User',     1),
    ('QwikWins Public Community',    'QWSPUBLIC', 'Cara',  'Returner',  'cara.returner@jcommunity.example', 'Pathfinder',         'User',     1),
    ('Acme Cafes Ltd',    'QWSACME', 'Alex',  'Manager',   'alex.manager@acmecafes.example', 'Cafe Manager',         'OrgAdmin', 0),
    ('Acme Cafes Ltd',    'QWSACME', 'Priya', 'Barista',   'priya.barista@acmecafes.example', 'Barista',             'User',     1),
    ('Acme Cafes Ltd',    'QWSACME', 'Sam',   'Barista',   'sam.barista@acmecafes.example',  'Barista',              'User',     1);

DECLARE @org varchar(80), @code varchar(20), @f varchar(30), @l varchar(30), @e varchar(60), @j varchar(100), @r varchar(20), @s bit, @o varchar(81);
DECLARE pp CURSOR LOCAL FAST_FORWARD FOR SELECT Org, Code, First, Last, Email, Job, Role, Subscriber FROM @people;
OPEN pp; FETCH NEXT FROM pp INTO @org, @code, @f, @l, @e, @j, @r, @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @o = '/' + @org;
    IF NOT EXISTS (SELECT 1 FROM QWS.Users WHERE uEmailAddress = @e)
        EXEC QWS.Users_Manage 'ADD', @inOrg = @o, @inFirstName = @f, @inLastName = @l, @inEmail = @e, @inJobTitle = @j, @inRole = @r;
    IF NOT EXISTS (SELECT 1 FROM QWS.Logins lg JOIN QWS.Users u ON u.UsersID = lg.UsersID WHERE u.uEmailAddress = @e)
        EXEC QWS.Logins_Manage 'CREATE', @inOrg = @code, @inUser = @e;
    IF @s = 1 AND NOT EXISTS (SELECT 1 FROM QWS.Groups_Members gm JOIN QWS.Groups g ON g.GroupsID = gm.GroupsID JOIN QWS.Users u ON u.UsersID = gm.UsersID
                              WHERE g.gName = 'Subscribers' AND u.uEmailAddress = @e)
        EXEC QWS.Groups_Manage 'ADDMEMBER', @inOrg = @o, @inGroup = 'Subscribers', @inUser = @e, @inRACI = 'R';
    FETCH NEXT FROM pp INTO @org, @code, @f, @l, @e, @j, @r, @s;
END
CLOSE pp; DEALLOCATE pp;
GO

SELECT Organisation = o.oName, Code = o.oLoginCode, Type = QWS.KWName(o.oTypeID), Parent = p.oName,
       People = (SELECT COUNT(*) FROM QWS.Users u WHERE u.OrganisationsID = o.OrganisationsID),
       Subscribers = (SELECT COUNT(*) FROM QWS.Groups_Members gm JOIN QWS.Groups g ON g.GroupsID = gm.GroupsID
                      WHERE g.OrganisationsID = o.OrganisationsID AND g.gName = 'Subscribers')
FROM   QWS.Organisations o LEFT JOIN QWS.Organisations p ON p.OrganisationsID = o.ParentOrganisationsID
WHERE  o.oName <> 'System'
ORDER  BY o.ID;
GO
