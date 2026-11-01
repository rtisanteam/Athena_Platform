/*  AthenaCE (Rtisan) portal administrators.

    Rab Bassi - PortalAdmin (super admin) in AthenaCE, user ID rbassi.
    The login is created INVITED (no password). The database never stores passwords - only the hash the portal
    produces - so the password is set through the portal's first-sign-in / set-password flow, which calls:
        EXEC ACE.Logins_Manage 'SETPASSWORD', @inOrg = '/AthenaCE', @inLoginAccount = 'rbassi', @inPwdHash = '<hash from the portal>';
    Safe to re-run: skips anything that already exists.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @U TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max),
                  c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max));       -- Users_View
DECLARE @L TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max),
                  c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max),
                  c17 nvarchar(max), c18 nvarchar(max), c19 nvarchar(max), c20 nvarchar(max), c21 nvarchar(max), c22 nvarchar(max), c23 nvarchar(max), c24 nvarchar(max),
                  c25 nvarchar(max));                                                                                                                         -- Logins_View
DECLARE @Org varchar(20) = ACE.GETOrganisationID('GETID', '/AthenaCE');

IF NOT EXISTS (SELECT 1 FROM ACE.Users WHERE OrganisationsID = @Org AND uEmailAddress = 'rab@rtisan.co.uk') BEGIN
    INSERT @U EXEC ACE.Users_Manage 'ADD', '/AthenaCE', @inFirstName = 'Rab', @inLastName = 'Bassi', @inEmail = 'rab@rtisan.co.uk',
                   @inRole = 'PortalAdmin', @inBy = 'Setup';
    PRINT 'Created Rab Bassi (PortalAdmin) in AthenaCE.';
END

IF NOT EXISTS (SELECT 1 FROM ACE.Logins l JOIN ACE.Users u ON u.UsersID = l.UsersID WHERE u.OrganisationsID = @Org AND u.uEmailAddress = 'rab@rtisan.co.uk') BEGIN
    INSERT @L EXEC ACE.Logins_Manage 'CREATE', @inOrg = '/AthenaCE', @inUser = 'rab@rtisan.co.uk', @inLoginAccount = 'rbassi', @inBy = 'Setup';
    PRINT 'Created login rbassi (invited - password to be set through the portal).';
END

SELECT Organisation, LoginAccount, UserName, Email, Role, HasPassword, PasswordExpired, TwoFactorRequired
FROM   ACE.Logins_View WHERE OrganisationsID = @Org;
