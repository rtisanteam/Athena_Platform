/*  Client: The Firm Ltd  (real client - a Customer of AthenaCE that manages compliance for its own clients)

    Creates the organisation (with the default ISO groups), at the top of its own tree, and its administrator,
    Gavin Whatrup (OrgAdmin of The Firm Ltd; as an Org Admin he can also work in the organisations that report into
    The Firm, such as TF-DemoClient).
    Address: 69 High Street, Rainham, Kent ME8 7HS. Gavin's job title: CISO.
    Safe to re-run: skips anything that already exists.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @O TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max),
                  c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max), c17 nvarchar(max));  -- Organisations_View
DECLARE @U TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max),
                  c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max));                                   -- Users_View

IF NOT EXISTS (SELECT 1 FROM ACE.Organisations WHERE oName = 'The Firm Ltd') BEGIN
    INSERT @O EXEC ACE.Organisations_Manage 'ADD', @inName = 'The Firm Ltd', @inType = 'Customer',
                   @inNotes = 'Customer of AthenaCE: manages ISO compliance for its own clients through AthenaCE.', @inBy = 'Setup';
    PRINT 'Created organisation The Firm Ltd (Customer).';
END
ELSE PRINT 'The Firm Ltd already exists.';

-- release 6.11.2.001: a Customer at the top of its own tree (was a Partner); its clients report into it
UPDATE ACE.Organisations
SET    oTypeID = ACE.GETKeywordID('GETID', '/System', 'OrgType', 'Customer'),
       oNotes  = 'Customer of AthenaCE: manages ISO compliance for its own clients through AthenaCE.',
       Modified = GETDATE(), ModifiedBy = 'Setup'
WHERE  oName = 'The Firm Ltd' AND oTypeID <> ACE.GETKeywordID('GETID', '/System', 'OrgType', 'Customer');
IF EXISTS (SELECT 1 FROM ACE.Organisations WHERE oName = 'The Firm Ltd' AND ParentOrganisationsID IS NOT NULL) BEGIN
    INSERT @O EXEC ACE.Organisations_Manage 'SETPARENT', @inOrg = '/The Firm Ltd', @inParent = '', @inBy = 'Setup';
    PRINT 'The Firm Ltd is at the top of its own tree.';
END

IF NOT EXISTS (SELECT 1 FROM ACE.Users WHERE OrganisationsID = ACE.GETOrganisationID('GETID', '/The Firm Ltd')
               AND uFirstName = 'Gavin' AND uLastName = 'Whatrup') BEGIN
    INSERT @U EXEC ACE.Users_Manage 'ADD', '/The Firm Ltd', @inFirstName = 'Gavin', @inLastName = 'Whatrup',
                   @inEmail = 'Gavin@abc.com', @inRole = 'OrgAdmin', @inBy = 'Setup';
    PRINT 'Created Gavin Whatrup as OrgAdmin of The Firm Ltd.';
END
ELSE PRINT 'Gavin Whatrup already exists in The Firm Ltd.';

-- sign-in: user ID gwhatrup, created invited (he sets his password through the portal)
IF NOT EXISTS (SELECT 1 FROM ACE.Logins l JOIN ACE.Users u ON u.UsersID = l.UsersID
               WHERE u.OrganisationsID = ACE.GETOrganisationID('GETID', '/The Firm Ltd') AND u.uFirstName = 'Gavin' AND u.uLastName = 'Whatrup') BEGIN
    DECLARE @L TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max),
                      c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max),
                      c17 nvarchar(max), c18 nvarchar(max), c19 nvarchar(max), c20 nvarchar(max), c21 nvarchar(max), c22 nvarchar(max), c23 nvarchar(max), c24 nvarchar(max),
                      c25 nvarchar(max));   -- Logins_View
    INSERT @L EXEC ACE.Logins_Manage 'CREATE', @inOrg = '/The Firm Ltd', @inUser = 'gavin@abc.com', @inLoginAccount = 'gwhatrup', @inBy = 'Setup';
    PRINT 'Created login gwhatrup for Gavin Whatrup (invited - password to be set through the portal).';
END

-- organisation address and Gavin's job title (applied every run, so changes here take effect on the next rebuild)
UPDATE ACE.Organisations
SET    oAddress1 = '69 High Street', oAddress2 = NULL, oTown = 'Rainham', oCounty = 'Kent', oPostCode = 'ME8 7HS', oCountry = 'United Kingdom'
WHERE  oName = 'The Firm Ltd'
AND    (ISNULL(oAddress1, '') <> '69 High Street' OR ISNULL(oTown, '') <> 'Rainham' OR ISNULL(oCounty, '') <> 'Kent' OR ISNULL(oPostCode, '') <> 'ME8 7HS');
UPDATE ACE.Users SET uJobTitle = 'CISO'
WHERE  OrganisationsID = ACE.GETOrganisationID('GETID', '/The Firm Ltd') AND uFirstName = 'Gavin' AND uLastName = 'Whatrup' AND ISNULL(uJobTitle, '') <> 'CISO';

SELECT Organisation, LoginAccount, UserName, Email, Role, HasPassword, PasswordExpired, TwoFactorRequired
FROM   ACE.Logins_View WHERE Organisation = 'The Firm Ltd';

SELECT v.Organisation, v.OrgType, v.ParentOrganisation, v.Users, v.Admins, v.Groups, v.Clients, o.oAddress1, o.oTown, o.oCounty, o.oPostCode
FROM   ACE.Organisations_View v JOIN ACE.Organisations o ON o.OrganisationsID = v.OrganisationsID WHERE v.Organisation = 'The Firm Ltd';
SELECT UserName = uFirstName + ' ' + uLastName, JobTitle = uJobTitle FROM ACE.Users
WHERE  OrganisationsID = ACE.GETOrganisationID('GETID', '/The Firm Ltd');


