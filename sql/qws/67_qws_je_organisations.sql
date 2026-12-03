/*  67_qws_je_organisations.sql  (QwikWins, 3 Dec 2026)

    Rab, 3 Dec 2026: restructure the QwikWins organisations for John Elford.
      QWS_Admin (QWSADMIN)            stays the Portal Admin organisation (Rab is its Portal Admin). Its name is kept:
                                      the code finds it by name (AdminOrgID, Users_Manage).
      QwikWins Public Share           becomes John Elford (QWSJEO), with the JE logo; John Elford is its admin (and so
                                      of the organisations below it). The Change Blockers diagnostic is in its Library.
      QwikWins Public Community       becomes JE-Recovery Learning System (QWSJERLS), still below John Elford, with the RLS
                                      logo; John Elford-Client and Annie User are its members (Users).
      Acme Cafes Ltd                  switched off: the organisation and its users inactive. Not deleted: its activity log
                                      is kept for good, and it can be switched back on.
    The new users have no password: an administrator sets one on each user's page (Create sign-in). Their email
    addresses are placeholders (.example) until the real ones are known.
    $(LogoJEO), $(LogoRLS): the logos' site paths (/org-logo/...), the files copied into the portal's logos folder first.
    Safe to run again: renames and codes are only applied when needed; users only added when missing.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @JEO nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode IN ('QWSSHARE', 'QWSJEO')),
        @RLS nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode IN ('QWSPUBLIC', 'QWSJERLS')),
        @Acme nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSACME'),
        @Inactive nvarchar(20) = QWS.KW('RecordState', 'Inactive'), @u nvarchar(20);
IF @JEO IS NULL OR @RLS IS NULL BEGIN RAISERROR('QwikWins Public Share / Community were not found.', 16, 1); RETURN; END

BEGIN TRAN;
-- John Elford (QWSJEO)
IF (SELECT oName FROM QWS.Organisations WHERE OrganisationsID = @JEO) <> 'John Elford'
    EXEC QWS.Organisations_Edit 'UPDATE', @JEO, @inName = 'John Elford', @inBy = 'Setup';
IF (SELECT oLoginCode FROM QWS.Organisations WHERE OrganisationsID = @JEO) <> 'QWSJEO'
    EXEC QWS.Organisations_Manage 'SETCODE', @inOrg = @JEO, @inCode = 'QWSJEO', @inBy = 'Setup';
EXEC QWS.Organisations_SetLogo @JEO, '$(LogoJEO)', 'Setup';

-- JE-Recovery Learning System (QWSJERLS), below John Elford
IF (SELECT oName FROM QWS.Organisations WHERE OrganisationsID = @RLS) <> 'JE-Recovery Learning System'
    EXEC QWS.Organisations_Edit 'UPDATE', @RLS, @inName = 'JE-Recovery Learning System', @inBy = 'Setup';
IF (SELECT oLoginCode FROM QWS.Organisations WHERE OrganisationsID = @RLS) <> 'QWSJERLS'
    EXEC QWS.Organisations_Manage 'SETCODE', @inOrg = @RLS, @inCode = 'QWSJERLS', @inBy = 'Setup';
EXEC QWS.Organisations_SetLogo @RLS, '$(LogoRLS)', 'Setup';

-- the people
IF NOT EXISTS (SELECT 1 FROM QWS.Users WHERE OrganisationsID = @JEO AND uFirstName = 'John' AND uLastName = 'Elford')
    EXEC QWS.Users_Manage 'ADD', @JEO, @inFirstName = 'John', @inLastName = 'Elford', @inEmail = 'john.elford@johnelford.example',
         @inJobTitle = 'Founder', @inRole = 'OrgAdmin', @inBy = 'Setup';
IF NOT EXISTS (SELECT 1 FROM QWS.Users WHERE OrganisationsID = @RLS AND uFirstName = 'John' AND uLastName = 'Elford-Client')
    EXEC QWS.Users_Manage 'ADD', @RLS, @inFirstName = 'John', @inLastName = 'Elford-Client', @inEmail = 'john.client@jerls.example',
         @inJobTitle = 'Member (John''s test login)', @inRole = 'User', @inBy = 'Setup';
IF NOT EXISTS (SELECT 1 FROM QWS.Users WHERE OrganisationsID = @RLS AND uFirstName = 'Annie' AND uLastName = 'User')
    EXEC QWS.Users_Manage 'ADD', @RLS, @inFirstName = 'Annie', @inLastName = 'User', @inEmail = 'annie.user@jerls.example',
         @inJobTitle = 'Member', @inRole = 'User', @inBy = 'Setup';

-- Acme Cafes Ltd: switched off (users first, then the organisation)
IF @Acme IS NOT NULL BEGIN
    DECLARE a CURSOR LOCAL FAST_FORWARD FOR SELECT UsersID FROM QWS.Users WHERE OrganisationsID = @Acme AND StatusID <> @Inactive;
    OPEN a; FETCH a INTO @u;
    WHILE @@FETCH_STATUS = 0 BEGIN EXEC QWS.Users_Manage 'DEACTIVATE', @Acme, @inUser = @u, @inBy = 'Setup'; FETCH a INTO @u; END
    CLOSE a; DEALLOCATE a;
    UPDATE QWS.Organisations SET StatusID = @Inactive, Modified = GETDATE(), ModifiedBy = 'Setup' WHERE OrganisationsID = @Acme AND StatusID <> @Inactive;
END
COMMIT;

SELECT CONCAT('ORG|', o.oLoginCode, '|', o.oName, '|', QWS.KWName(o.oTypeID), '|', QWS.KWName(o.StatusID), '|below ', p.oName, '|', o.oLogoPath)
FROM QWS.Organisations o LEFT JOIN QWS.Organisations p ON p.OrganisationsID = o.ParentOrganisationsID ORDER BY o.ID;
SELECT CONCAT('USER|', o.oLoginCode, '|', u.uFullName, '|', u.uLoginAccount, '|', QWS.KWName(u.uRoleID), '|', QWS.KWName(u.StatusID),
              '|', CASE WHEN EXISTS (SELECT 1 FROM QWS.Logins l WHERE l.UsersID = u.UsersID AND l.LoginPwdHash IS NOT NULL) THEN 'has a password' ELSE 'no password yet' END)
FROM QWS.Users u JOIN QWS.Organisations o ON o.OrganisationsID = u.OrganisationsID ORDER BY o.ID, u.ID;
