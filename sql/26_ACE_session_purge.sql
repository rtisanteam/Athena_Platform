/*  AthenaCE - session housekeeping.

    ACE.Session_Purge
      1. closes sessions that were never signed out and are past their idle or absolute timeout
         (including sign-ins abandoned part-way): Stage Ended, reason Expired
      2. deletes ended sessions older than Security / SessionRetentionDays (90), in batches of 5,000
      3. records what it did in ACE.Logins_AuditTrail (Action SessionPurge)
      No parameters - retention always comes from the setting, so it is safe to call from anywhere.
      Sign-in history in Logins_AuditTrail is kept; only ACE.Sessions rows are removed.
    ACE.Session_PurgeIfDue
      runs Session_Purge when the last purge was more than Security / SessionPurgeHours (24) ago.
      Session_Login v1.1 calls it, so housekeeping happens without SQL Server Agent (not available on Express).
    Manual run:  EXEC ACE.Session_Purge;
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
SELECT @SysOrg, @Active, 'ACE.Sessions', 'Security', k.kName, k.kDescription, k.kOrder, k.kValue, GETDATE(), 'System'
FROM   (VALUES ('SessionRetentionDays', 'Days to keep ended sessions before deleting', 4, 90),
               ('SessionPurgeHours',    'Hours between automatic session purges',     5, 24)) k (kName, kDescription, kOrder, kValue)
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = 'Security' AND x.kName = k.kName);
GO

CREATE OR ALTER PROCEDURE ACE.Session_Purge (@inQuiet bit = 0)
as
--[Purpose : close abandoned sessions and delete ended ones older than the retention setting
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Now datetime = getdate(), @Idle int, @Days int, @Closed int = 0, @Deleted int = 0, @Batch int = 1

select  @Idle = cast(kSelectedValue as int) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionIdleMinutes'
select  @Days = cast(kSelectedValue as int) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionRetentionDays'
select  @Idle = isnull(@Idle, 30), @Days = isnull(@Days, 90)

-- 1. abandoned sessions (never signed out, past a timeout)
update  ACE.Sessions
set     sStage = 'Ended', sEnded = @Now, sEndReason = 'Expired'
where   sEnded is null
and     ( sExpires <= @Now or dateadd(minute, @Idle, sLastSeen) <= @Now )
set @Closed = @@rowcount

-- 2. ended sessions past retention, in batches
while @Batch > 0 BEGIN
    delete top (5000) from ACE.Sessions where sEnded < dateadd(day, -@Days, @Now)
    set @Batch = @@rowcount
    set @Deleted += @Batch
END

-- 3. record it
insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, NewValue)
values (@Now, 'Session_Purge', 'System', 'SessionPurge', 'Sessions',
        concat('Closed ', @Closed, ' abandoned; deleted ', @Deleted, ' ended more than ', @Days, ' days ago'))

if isnull(@inQuiet, 0) = 0
    select  ClosedAbandoned = @Closed, Deleted = @Deleted, RetentionDays = @Days,
            Remaining = (select count(*) from ACE.Sessions),
            StillOpen = (select count(*) from ACE.Sessions where sEnded is null)
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_PurgeIfDue
as
--[Purpose : run Session_Purge (quietly) if the last purge was more than Security / SessionPurgeHours ago
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Hours int, @Last datetime
select  @Hours = isnull(cast(kSelectedValue as int), 24) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionPurgeHours'
select  @Last = max([DateTime]) from ACE.Logins_AuditTrail where Action = 'SessionPurge'
if @Last is null or dateadd(hour, isnull(@Hours, 24), @Last) <= getdate()
    exec ACE.Session_Purge @inQuiet = 1
return 0
GO
CREATE OR ALTER PROCEDURE ACE.Session_Login (
        @inOrg          varchar(81),            -- company code (e.g. OURC)
        @inLoginAccount nvarchar(60),           -- user ID
        @inPasswordOk   bit,                    -- the portal's password check result
        @inClientInfo   varchar(200) = null     -- IP address / browser, kept with the session
)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    runs the session purge when it is due (Session_PurgeIfDue)
set nocount on
set xact_abort on
declare @LoginsID nvarchar(20), @Account nvarchar(60), @UserID nvarchar(20), @OrgID nvarchar(20), @Now datetime = getdate(),
        @Token varchar(64), @Stage varchar(20), @MaxHours int

exec sp_set_session_context N'ACE.Portal', 1

select  @LoginsID = l.LoginsID, @Account = l.LoginAccount, @UserID = l.UsersID, @OrgID = l.OrganisationsID
from    ACE.Logins l
where   l.OrganisationsID = ACE.GETOrganisationID('GETID', @inOrg) and l.LoginAccount = lower(trim(@inLoginAccount))
if @LoginsID is null BEGIN raiserror('Sign-in failed.', 16, 1); return 1; END

if exists (select 1 from ACE.Logins_View where LoginsID = @LoginsID and (IsLocked = 1 or IsActive = 0)) BEGIN
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Session_Login', @Account, 'LoginRefused', 'Logins', @LoginsID, @inClientInfo)
    raiserror('This account is locked or inactive.', 16, 1); return 1;
END

if exists (select 1 from ACE.Logins where LoginsID = @LoginsID and LoginPwdHash is null) BEGIN
    raiserror('This account has no password yet - use account set-up (Session_BeginSetup).', 16, 1); return 1;
END

if isnull(@inPasswordOk, 0) = 0 BEGIN
    update  ACE.Logins
    set     LoginFailedAttempts = LoginFailedAttempts + 1,
            LoginLockedUntil    = case when LoginFailedAttempts + 1 >= 5 then dateadd(minute, 15, @Now) else LoginLockedUntil end
    where   LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    select  @Now, 'Session_Login', @Account, case when LoginLockedUntil > @Now then 'LoginFailedLocked' else 'LoginFailed' end,
            'Logins', @LoginsID, concat(LoginFailedAttempts, ' failed attempt(s); ', @inClientInfo)
    from    ACE.Logins where LoginsID = @LoginsID
    raiserror('Sign-in failed.', 16, 1); return 1;
END

update ACE.Logins set LastLogin = @Now, LoginFailedAttempts = 0, LoginLockedUntil = null where LoginsID = @LoginsID

exec ACE.Session_PurgeIfDue   -- housekeeping, at most every Security / SessionPurgeHours

select  @MaxHours = isnull(cast(kSelectedValue as int), 12) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionMaxHours'
set @Token = convert(varchar(64), crypt_gen_random(32), 2)
set @Stage = ACE.Session_NextStage(@LoginsID, 0)

insert into ACE.Sessions (OrganisationsID, UsersID, LoginsID, TokenHash, sStage, ActiveOrganisationsID, AccessLevel,
                          sStarted, sLastSeen, sExpires, sClientInfo)
values (@OrgID, @UserID, @LoginsID, hashbytes('SHA2_256', @Token), @Stage, @OrgID, 'Own',
        @Now, @Now, dateadd(hour, isnull(@MaxHours, 12), @Now), @inClientInfo)
update ACE.Sessions set SessionsID = concat('S', ID) where SessionsID is null and TokenHash = hashbytes('SHA2_256', @Token)

insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_Login', @Account, 'LoginSuccess', 'Logins', @LoginsID, concat('Next: ', @Stage, '; ', @inClientInfo))

select SessionToken = @Token, Stage = @Stage, v.UserName, v.Organisation, v.Role, TwoFactorEmail = v.Email,
       ExpiresAt = dateadd(hour, isnull(@MaxHours, 12), @Now)
from   ACE.Logins_View v where v.LoginsID = @LoginsID
return 0
GO



