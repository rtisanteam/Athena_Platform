/*  AthenaCE (Rtisan) - the super admins. AthenaCE holds Portal Admins only.

    Rab Bassi     rab@rtisan.co.uk      user ID rbassi
    Sunil Samra   sunil@rtisan.co.uk    user ID ssamra
    Logins are created INVITED (no password). Scripts never hold passwords: an administrator sets a first password with
        EXEC ACE.Logins_SetPassword 'ACEADMIN', '<user ID>', @inPassword = N'...', @inMustChange = 1
    and the person chooses their own at first sign-in.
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

DECLARE @Admins TABLE (Seq int IDENTITY, First varchar(30), Last varchar(30), Email varchar(60), UserID nvarchar(60));
INSERT @Admins (First, Last, Email, UserID) VALUES
    ('Rab',   'Bassi', 'rab@rtisan.co.uk',   'rbassi'),
    ('Sunil', 'Samra', 'sunil@rtisan.co.uk', 'ssamra');

DECLARE @i int = 1, @First varchar(30), @Last varchar(30), @Email varchar(60), @UserID nvarchar(60);
WHILE @i <= (SELECT MAX(Seq) FROM @Admins) BEGIN
    SELECT @First = First, @Last = Last, @Email = Email, @UserID = UserID FROM @Admins WHERE Seq = @i;
    IF NOT EXISTS (SELECT 1 FROM ACE.Users WHERE OrganisationsID = @Org AND uEmailAddress = @Email) BEGIN
        DELETE @U;
        INSERT @U EXEC ACE.Users_Manage 'ADD', '/AthenaCE', @inFirstName = @First, @inLastName = @Last, @inEmail = @Email,
                       @inRole = 'PortalAdmin', @inBy = 'Setup';
        PRINT CONCAT('Created ', @First, ' ', @Last, ' (Portal Admin) in AthenaCE.');
    END
    IF NOT EXISTS (SELECT 1 FROM ACE.Logins l JOIN ACE.Users u ON u.UsersID = l.UsersID WHERE u.OrganisationsID = @Org AND u.uEmailAddress = @Email) BEGIN
        DELETE @L;
        INSERT @L EXEC ACE.Logins_Manage 'CREATE', @inOrg = '/AthenaCE', @inUser = @Email, @inLoginAccount = @UserID, @inBy = 'Setup';
        PRINT CONCAT('Created login ', @UserID, ' (invited).');
    END
    SET @i += 1;
END

SELECT Organisation, LoginAccount, UserName, Email, Role, HasPassword, PasswordExpired, TwoFactorRequired
FROM   ACE.Logins_View WHERE OrganisationsID = @Org ORDER BY LoginAccount;
GO
