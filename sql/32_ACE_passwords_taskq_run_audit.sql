/*  32_ACE_passwords_taskq_run_audit.sql

    1. Passwords are hashed in the database (the portal no longer hashes or checks them)
         ACE.Password_Hash(@inPassword, @inSalt)      'S1$' + salt + '$' + SHA2-512 of (secret word + salt + password)
         ACE.Password_Verify(@inPassword, @inStored)   1 = matches
       Each password gets its own random salt, so two users with the same password get different hashes.
       The secret word is kept only inside Password_Hash in the database, never in this script: rebuild.ps1 passes it
       from the ACE_PASSWORD_PEPPER environment variable (-v PasswordPepper). Changing it makes every stored password invalid
       (users would have to reset), so treat it as fixed; it should move to Azure Key Vault later.
       Minimum length: keyword Security / PasswordMinLength (10).

       Portal calls (plain password in, nothing about the hash comes back out):
         EXEC ACE.Session_SignIn         'OURC', 'amorgan', @inPassword = N'...', @inClientInfo = '<ip / browser>'
         EXEC ACE.Session_SetPassword    @inToken, @inNewPassword = N'...' [, @inCurrentPassword = N'...']
                                            current password required once the session is Active (self-service change)
         EXEC ACE.Logins_SetPassword     'OURC', 'amorgan', @inPassword = N'...' [, @inMustChange = 1]
                                            admin set / reset (Org Admin, via Logins_Manage SETPASSWORD)
       Logins_Manage GETCREDENTIAL (which returned the hash to the portal) is now denied from the portal.

    2. ACE.TaskQ_RunAll - one call to run the task queue for ACE and every premium schema in the directory.
       Run it from a timed event every minute:  EXEC ACE.TaskQ_RunAll;

    3. Auditing: the Audit / All default is now 1 (see 12). Clearing the Transactions_ tables and switching
       auditing on in an existing database is admin\clear_transactions_enable_audit.sql.

    Safe to run again.
*/
SET NOCOUNT ON;
GO

DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
SELECT @SysOrg, @Active, 'ACE.Logins', 'Security', 'PasswordMinLength', 'Minimum number of characters in a password', 6, 10, GETDATE(), 'System'
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = 'Security' AND x.kName = 'PasswordMinLength');
GO

---------------------------------------------------------------------------------------------- hashing
-- The secret word is not kept in this script (it is in source control): rebuild.ps1 passes it in from the
-- ACE_PASSWORD_PEPPER environment variable. Without it, an existing Password_Hash is left exactly as it is.
DECLARE @Pepper nvarchar(200) = N'$(PasswordPepper)', @sql nvarchar(max);
SET @Pepper = REPLACE(@Pepper, '''', '''''');   -- quoted once more for the literal inside the function
IF @Pepper IN (N'', N'-')
BEGIN
    IF OBJECT_ID('ACE.Password_Hash') IS NULL
        RAISERROR('Set the ACE_PASSWORD_PEPPER environment variable (the password secret word) - Password_Hash does not exist yet.', 16, 1);
    ELSE
        PRINT 'Password_Hash kept as it is (no secret word supplied).';
END
ELSE
BEGIN
    SET @sql = N'CREATE OR ALTER FUNCTION ACE.Password_Hash (@inPassword nvarchar(128), @inSalt varchar(32))
RETURNS varchar(255)
AS
--[Purpose : salted, keyed SHA2-512 password hash, stored as ''S1$<salt>$<hash>''
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    secret word supplied at build time, not kept in the script
BEGIN
    if @inPassword is null or isnull(@inSalt, '''') = '''' return null
    return ''S1$'' + @inSalt + ''$'' + convert(varchar(128), hashbytes(''SHA2_512'', N''' + @Pepper + ''' + cast(@inSalt as nvarchar(32)) + @inPassword), 2)
END';
    EXEC sp_executesql @sql;
    PRINT 'Password_Hash created with the supplied secret word.';
END
GO

CREATE OR ALTER FUNCTION ACE.Password_Verify (@inPassword nvarchar(128), @inStored varchar(255))
RETURNS bit
AS
--[Purpose : 1 when @inPassword matches the stored hash
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
BEGIN
    declare @Salt varchar(32)
    if @inPassword is null or @inStored not like 'S1$%$%' return 0
    set @Salt = substring(@inStored, 4, charindex('$', @inStored, 4) - 4)
    return case when ACE.Password_Hash(@inPassword, @Salt) = @inStored then 1 else 0 end
END
GO

CREATE OR ALTER PROCEDURE ACE.Password_New (@inPassword nvarchar(128), @outHash varchar(255) output)
as
--[Purpose : check the password rules and return a new salted hash
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Min int = isnull((select top 1 kSelectedValue from ACE.Keywords
                           where OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'PasswordMinLength'), 10)
set @outHash = null
if len(isnull(@inPassword, '')) < @Min BEGIN raiserror('The password must be at least %d characters.', 16, 1, @Min); return 1; END
set @outHash = ACE.Password_Hash(@inPassword, convert(varchar(32), crypt_gen_random(16), 2))
return 0
GO

---------------------------------------------------------------------------------------------- portal calls
CREATE OR ALTER PROCEDURE ACE.Session_SignIn (
        @inOrg          varchar(81),            -- company code (e.g. OURC)
        @inLoginAccount nvarchar(60),           -- user ID
        @inPassword     nvarchar(128),
        @inClientInfo   varchar(200) = null
)
as
--[Purpose : sign-in with a password: checks it against the stored hash and hands the result to Session_Login
--[          (which counts failures, locks the account and starts the session)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Stored varchar(255), @Ok bit
select  @Stored = l.LoginPwdHash
from    ACE.Logins l
where   l.OrganisationsID = ACE.GETOrganisationID('GETID', @inOrg) and l.LoginAccount = lower(trim(@inLoginAccount))
set @Ok = ACE.Password_Verify(@inPassword, @Stored)
exec ACE.Session_Login @inOrg, @inLoginAccount, @inPasswordOk = @Ok, @inClientInfo = @inClientInfo
GO

CREATE OR ALTER PROCEDURE ACE.Session_SetPassword (
        @inToken            varchar(64),
        @inNewPassword      nvarchar(128),
        @inCurrentPassword  nvarchar(128) = null    -- required once the session is Active
)
as
--[Purpose : the signed-in user sets a new password (required step after sign-in / set-up, or self-service)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @LoginsID nvarchar(20), @Stage varchar(20), @Stored varchar(255), @Hash varchar(255), @rc int

select  @LoginsID = s.LoginsID, @Stage = s.sStage, @Stored = l.LoginPwdHash
from    ACE.Sessions s
join    ACE.Logins l on l.LoginsID = s.LoginsID
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sEnded is null and s.sExpires > getdate()
if @LoginsID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END

if @Stage = 'Active' and ACE.Password_Verify(@inCurrentPassword, @Stored) = 0 BEGIN
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    select getdate(), 'Session_SetPassword', LoginAccount, 'PasswordChangeRefused', 'Logins', LoginsID, 'current password incorrect'
    from   ACE.Logins where LoginsID = @LoginsID
    raiserror('The current password is incorrect.', 16, 1); return 1;
END
if @Stored is not null and ACE.Password_Verify(@inNewPassword, @Stored) = 1 BEGIN
    raiserror('The new password must be different from the current one.', 16, 1); return 1;
END

exec @rc = ACE.Password_New @inNewPassword, @Hash output
if @rc <> 0 return @rc
exec @rc = ACE.Session_ChangePassword @inToken, @Hash
return @rc
GO

CREATE OR ALTER PROCEDURE ACE.Logins_SetPassword (
        @inOrg          varchar(81),
        @inLoginAccount nvarchar(60),
        @inPassword     nvarchar(128),
        @inMustChange   bit          = 1,       -- 1 = admin reset: the user must change it at the next sign-in
        @inBy           varchar(20)  = 'System'
)
as
--[Purpose : an administrator sets or resets a password (permission checked by Logins_Manage SETPASSWORD)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Hash varchar(255), @rc int
exec @rc = ACE.Password_New @inPassword, @Hash output
if @rc <> 0 return @rc
exec @rc = ACE.Logins_Manage 'SETPASSWORD', @inOrg = @inOrg, @inLoginAccount = @inLoginAccount, @inPwdHash = @Hash,
                             @inMustChange = @inMustChange, @inBy = @inBy
return @rc
GO

MERGE ACE.Security_Permissions AS t
USING (VALUES ('Logins_Manage', 'GETCREDENTIAL', 'Deny', 'passwords are checked in the database (Session_SignIn)')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND t.Requirement <> s.Requirement THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = 'Setup'
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO

---------------------------------------------------------------------------------------------- task queue: one call for every schema
CREATE OR ALTER PROCEDURE ACE.TaskQ_RunAll (
        @inMaxSeconds   int = 50                -- per schema
)
as
--[Purpose : run the task queue (schedules, then queued tasks) for ACE and each premium schema in the directory.
--[          Call it every minute from a timed event. Never from the portal.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
if ACE.Session_IsPortal() = 1 BEGIN raiserror('The task worker does not run from the portal.', 16, 1); return 1; END
declare @s sysname, @sql nvarchar(400), @Worker varchar(100)

declare sc cursor local fast_forward for
    select 'ACE'
    union
    select o.oSchemaName from ACE.Organisations o
    where  o.oSchemaName is not null and o.oSchemaName <> 'ACE' and object_id(quotename(o.oSchemaName) + '.TaskQ_Manager', 'P') is not null
open sc; fetch next from sc into @s
while @@fetch_status = 0 BEGIN
    set @Worker = concat('TaskQ_RunAll / ', @s)
    set @sql = N'exec ' + quotename(@s) + N'.TaskQ_Manager @inMaxSeconds = @m, @inWorker = @w'
    begin try
        exec sp_executesql @sql, N'@m int, @w varchar(100)', @m = @inMaxSeconds, @w = @Worker
    end try
    begin catch
        print concat('TaskQ_RunAll: ', @s, ' failed - ', error_message())   -- carry on with the next schema
    end catch
    fetch next from sc into @s
END
close sc; deallocate sc
return 0
GO

MERGE ACE.Security_Permissions AS t
USING (VALUES ('TaskQ_RunAll', '*', 'Deny', 'the worker runs outside the portal')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO
