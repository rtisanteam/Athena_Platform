/*  04_CFG_demo_people.sql  (CFGC demo clients - two people each, with sign-ins)

    Each demo client gets a Finance Director (Org Admin: manages the client's people and settings) and a Credit
    Controller (User). People are named after their roles, as in the Athena-CE demo clients; the email addresses use
    the reserved .example domain, so nothing can ever be sent to them.
    Sign-ins are created here without a password; temporary passwords are set separately and given to the person
    privately (never in a script). Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

DECLARE @people TABLE (Org varchar(80), Code varchar(20), First varchar(30), Last varchar(30), Email varchar(60), Job varchar(100), Role varchar(20));
INSERT @people VALUES
    ('EXN',        'CFGEXN',     'Ellie', 'Finance-Director',  'ellie.finance-director@exn.example',      'Finance Director',  'OrgAdmin'),
    ('EXN',        'CFGEXN',     'Ethan', 'Credit-Controller', 'ethan.credit-controller@exn.example',     'Credit Controller', 'User'),
    ('Nova Forge', 'CFGNOVA',    'Nadia', 'Finance-Director',  'nadia.finance-director@novaforge.example', 'Finance Director', 'OrgAdmin'),
    ('Nova Forge', 'CFGNOVA',    'Noah',  'Credit-Controller', 'noah.credit-controller@novaforge.example', 'Credit Controller', 'User'),
    ('Seismic',    'CFGSEISMIC', 'Sara',  'Finance-Director',  'sara.finance-director@seismic.example',   'Finance Director',  'OrgAdmin'),
    ('Seismic',    'CFGSEISMIC', 'Sam',   'Credit-Controller', 'sam.credit-controller@seismic.example',   'Credit Controller', 'User');

DECLARE @org varchar(80), @code varchar(20), @f varchar(30), @l varchar(30), @e varchar(60), @j varchar(100), @r varchar(20);
DECLARE pp CURSOR LOCAL FAST_FORWARD FOR SELECT Org, Code, First, Last, Email, Job, Role FROM @people;
OPEN pp; FETCH NEXT FROM pp INTO @org, @code, @f, @l, @e, @j, @r;
WHILE @@FETCH_STATUS = 0 BEGIN
    DECLARE @o varchar(81) = '/' + @org;
    IF NOT EXISTS (SELECT 1 FROM CFG.Users WHERE uEmailAddress = @e)
        EXEC CFG.Users_Manage 'ADD', @inOrg = @o, @inFirstName = @f, @inLastName = @l, @inEmail = @e, @inJobTitle = @j, @inRole = @r;
    IF NOT EXISTS (SELECT 1 FROM CFG.Logins l JOIN CFG.Users u ON u.UsersID = l.UsersID WHERE u.uEmailAddress = @e)
        EXEC CFG.Logins_Manage 'CREATE', @inOrg = @code, @inUser = @e;
    FETCH NEXT FROM pp INTO @org, @code, @f, @l, @e, @j, @r;
END
CLOSE pp; DEALLOCATE pp;
GO

SELECT Organisation = o.oName, Code = o.oLoginCode, Person = u.uFullName, UserID = l.LoginAccount, Role = r.kName, u.uJobTitle
FROM   CFG.Users u
JOIN   CFG.Organisations o ON o.OrganisationsID = u.OrganisationsID
LEFT JOIN CFG.Logins l ON l.UsersID = u.UsersID
LEFT JOIN CFG.Keywords r ON r.KeywordsID = u.uRoleID
WHERE  o.oLoginCode IN ('CFGEXN', 'CFGNOVA', 'CFGSEISMIC')
ORDER  BY o.oName, u.uLastName DESC;
GO
