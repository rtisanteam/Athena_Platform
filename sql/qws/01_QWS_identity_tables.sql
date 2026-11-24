/*  01_QWS_identity_tables.sql  (QwikWins foundation - the sign-in, people, groups and task queue tables)

    The same structure as Athena-CE, generated from the ACE schema on 9 November 2026 and kept here as QwikWins's own copy:
        Security_Permissions, LogEvents, Users, Logins, Logins_AuditTrail, Sessions, Groups, Groups_Members,
        TaskQ_Types, TaskQ, TaskQ_Schedules  (+ Transactions_ archive tables for Users, Logins, Groups, Groups_Members)
    Organisations, Keywords and CodeStore already exist in QWS; Organisations gains oLoginCodeOld (as in Athena-CE 6.11.9.001).
    The MasterTriggers are created by 03 from the CodeStore template. Safe to run again: existing tables are left alone.
*/
SET NOCOUNT ON;
GO

IF COL_LENGTH('QWS.Organisations', 'oLoginCodeOld') IS NULL
    ALTER TABLE QWS.Organisations ADD oLoginCodeOld varchar(20) NULL;
IF COL_LENGTH('QWS.Transactions_Organisations', 'oLoginCodeOld') IS NULL
    ALTER TABLE QWS.Transactions_Organisations ADD oLoginCodeOld varchar(20) NULL;
-- sign-in policy defaults, as Athena-CE (script 17, restored by 43)
IF OBJECT_ID('QWS.DF_Organisations_PwdDays') IS NULL
    ALTER TABLE QWS.Organisations ADD CONSTRAINT DF_Organisations_PwdDays  DEFAULT 90 FOR oPasswordExpiryDays;
IF OBJECT_ID('QWS.DF_Organisations_2FADays') IS NULL
    ALTER TABLE QWS.Organisations ADD CONSTRAINT DF_Organisations_2FADays  DEFAULT 30 FOR oTwoFactorDays;
IF OBJECT_ID('QWS.DF_Organisations_Force2FA') IS NULL
    ALTER TABLE QWS.Organisations ADD CONSTRAINT DF_Organisations_Force2FA DEFAULT 0  FOR oForce2FA;
GO
-- the archive copies with SELECT *, so Transactions_Organisations must still line up (3 audit columns first)
IF EXISTS (SELECT 1 FROM sys.columns b WHERE b.object_id = OBJECT_ID('QWS.Organisations')
           AND NOT EXISTS (SELECT 1 FROM sys.columns a WHERE a.object_id = OBJECT_ID('QWS.Transactions_Organisations')
                           AND a.name = b.name AND a.column_id = b.column_id + 3))
    RAISERROR('Transactions_Organisations no longer lines up with Organisations.', 16, 1);
GO

IF OBJECT_ID('QWS.Security_Permissions') IS NULL BEGIN
CREATE TABLE QWS.[Security_Permissions] (
    [ProcName] sysname NOT NULL,
    [Command] varchar(30) NOT NULL,
    [Requirement] varchar(20) NOT NULL,
    [Notes] varchar(200) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    CONSTRAINT [PK_Security_Permissions] PRIMARY KEY CLUSTERED ([ProcName], [Command]),
    CONSTRAINT [CK_Security_Permissions_Req] CHECK ([Requirement]='Deny' OR [Requirement]='PortalAdmin' OR [Requirement]='OrgAdmin' OR [Requirement]='Write' OR [Requirement]='Any' OR [Requirement]='Public')
);
END
GO

IF OBJECT_ID('QWS.LogEvents') IS NULL BEGIN
CREATE TABLE QWS.[LogEvents] (
    [MsgDate] datetime NULL,
    [MsgSource] varchar(50) NULL,
    [MSGLevel] int NULL,
    [MsgRC] int NULL,
    [MsgResult] real NULL,
    [MsgText] varchar(max) NULL
);
END
GO

IF OBJECT_ID('QWS.Users') IS NULL BEGIN
CREATE TABLE QWS.[Users] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [UsersID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [uFirstName] varchar(30) NOT NULL,
    [uMiddleName] varchar(30) NULL,
    [uLastName] varchar(30) NOT NULL,
    [uNickName] varchar(30) NULL,
    [uUserCode] varchar(30) NOT NULL,
    [uEmailAddress] varchar(60) NOT NULL,
    [uLoginEnabled] varchar(5) NULL,
    [uLoginAccount] nvarchar(60) NULL,
    [uLoginPwd] nvarchar(20) NULL,
    [uFullName] varchar(100) NULL,
    [uDateofBirth] datetime NULL,
    [uBirthGender] nvarchar(20) NULL,
    [uAddress1] nvarchar(100) NULL,
    [uAddress2] nvarchar(100) NULL,
    [uTown] nvarchar(50) NULL,
    [uCity] nvarchar(50) NULL,
    [uCounty] nvarchar(50) NULL,
    [uPostCode] nvarchar(20) NULL,
    [uCountry] nvarchar(50) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [uJobTitle] varchar(100) NULL,
    [uRoleID] nvarchar(20) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL,
    PRIMARY KEY CLUSTERED ([OrganisationsID], [uEmailAddress])
);
END
GO

IF OBJECT_ID('QWS.Transactions_Users') IS NULL BEGIN
CREATE TABLE QWS.[Transactions_Users] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [UsersID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [uFirstName] varchar(30) NOT NULL,
    [uMiddleName] varchar(30) NULL,
    [uLastName] varchar(30) NOT NULL,
    [uNickName] varchar(30) NULL,
    [uUserCode] varchar(30) NOT NULL,
    [uEmailAddress] varchar(60) NULL,
    [uLoginEnabled] varchar(5) NULL,
    [uLoginAccount] nvarchar(60) NULL,
    [uLoginPwd] nvarchar(20) NULL,
    [uFullName] varchar(100) NULL,
    [uDateofBirth] datetime NULL,
    [uBirthGender] nvarchar(20) NULL,
    [uAddress1] nvarchar(100) NULL,
    [uAddress2] nvarchar(100) NULL,
    [uTown] nvarchar(50) NULL,
    [uCity] nvarchar(50) NULL,
    [uCounty] nvarchar(50) NULL,
    [uPostCode] nvarchar(20) NULL,
    [uCountry] nvarchar(50) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [uJobTitle] varchar(100) NULL,
    [uRoleID] nvarchar(20) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL
);
END
GO

IF OBJECT_ID('QWS.Logins') IS NULL BEGIN
CREATE TABLE QWS.[Logins] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [LoginsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [LoginAccount] nvarchar(60) NOT NULL,
    [LoginPwd] nvarchar(20) NULL,
    [LoginPwdDays] int NULL,
    [LastLogin] datetime NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [UsersID] nvarchar(20) NULL,
    [LoginPwdHash] varchar(255) NULL,
    [LoginPwdChanged] datetime NULL,
    [LoginMustChangePwd] bit NOT NULL CONSTRAINT [DF_Logins_MustChange] DEFAULT ((1)),
    [LoginForce2FA] bit NOT NULL CONSTRAINT [DF_Logins_Force2FA] DEFAULT ((0)),
    [LoginLast2FA] datetime NULL,
    [LoginFailedAttempts] int NOT NULL CONSTRAINT [DF_Logins_Failed] DEFAULT ((0)),
    [LoginLockedUntil] datetime NULL,
    [Login2FACodeHash] varbinary(32) NULL,
    [Login2FACodeExpires] datetime NULL,
    [Login2FAAttempts] int NULL,
    PRIMARY KEY CLUSTERED ([OrganisationsID], [LoginAccount])
);
END
GO

IF OBJECT_ID('QWS.Transactions_Logins') IS NULL BEGIN
CREATE TABLE QWS.[Transactions_Logins] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [LoginsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [LoginAccount] nvarchar(60) NOT NULL,
    [LoginPwd] nvarchar(20) NULL,
    [LoginPwdDays] int NULL,
    [LastLogin] datetime NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [UsersID] nvarchar(20) NULL,
    [LoginPwdHash] varchar(255) NULL,
    [LoginPwdChanged] datetime NULL,
    [LoginMustChangePwd] bit NULL,
    [LoginForce2FA] bit NULL,
    [LoginLast2FA] datetime NULL,
    [LoginFailedAttempts] int NULL,
    [LoginLockedUntil] datetime NULL,
    [Login2FACodeHash] varbinary(32) NULL,
    [Login2FACodeExpires] datetime NULL,
    [Login2FAAttempts] int NULL
);
END
GO

IF OBJECT_ID('QWS.Logins_AuditTrail') IS NULL BEGIN
CREATE TABLE QWS.[Logins_AuditTrail] (
    [ID] int IDENTITY(1,1) NOT NULL,
    [DateTime] datetime NOT NULL,
    [Script] nvarchar(255) NULL,
    [UserName] nvarchar(255) NULL,
    [Action] nvarchar(255) NULL,
    [TableName] nvarchar(255) NULL,
    [Field] nvarchar(255) NULL,
    [KeyValue] nvarchar(max) NULL,
    [OldValue] nvarchar(max) NULL,
    [NewValue] nvarchar(max) NULL,
    PRIMARY KEY CLUSTERED ([ID])
);
END
GO

IF OBJECT_ID('QWS.Sessions') IS NULL BEGIN
CREATE TABLE QWS.[Sessions] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [SessionsID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [UsersID] nvarchar(20) NOT NULL,
    [LoginsID] nvarchar(20) NOT NULL,
    [TokenHash] varbinary(32) NOT NULL,
    [sStage] varchar(20) NOT NULL,
    [s2FADone] bit NOT NULL CONSTRAINT [DF_Sessions_2FADone] DEFAULT ((0)),
    [ActiveOrganisationsID] nvarchar(20) NOT NULL,
    [AccessLevel] varchar(10) NOT NULL,
    [sStarted] datetime NOT NULL,
    [sLastSeen] datetime NOT NULL,
    [sExpires] datetime NOT NULL,
    [sEnded] datetime NULL,
    [sEndReason] varchar(30) NULL,
    [sClientInfo] varchar(200) NULL,
    [PersonaUsersID] nvarchar(20) NULL,
    [PersonaOrganisationsID] nvarchar(20) NULL,
    [PersonaStarted] datetime NULL,
    CONSTRAINT [PK_Sessions] PRIMARY KEY CLUSTERED ([ID])
);
CREATE UNIQUE NONCLUSTERED INDEX [UX_Sessions_TokenHash] ON QWS.[Sessions] ([TokenHash]);
END
GO

IF OBJECT_ID('QWS.Groups') IS NULL BEGIN
CREATE TABLE QWS.[Groups] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [GroupsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [gName] varchar(60) NOT NULL,
    [gDescription] varchar(400) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL,
    CONSTRAINT [PK_Groups] PRIMARY KEY CLUSTERED ([OrganisationsID], [gName])
);
END
GO

IF OBJECT_ID('QWS.Transactions_Groups') IS NULL BEGIN
CREATE TABLE QWS.[Transactions_Groups] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [GroupsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NULL,
    [gName] varchar(60) NULL,
    [gDescription] varchar(400) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL
);
END
GO

IF OBJECT_ID('QWS.Groups_Members') IS NULL BEGIN
CREATE TABLE QWS.[Groups_Members] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [Groups_MembersID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [GroupsID] nvarchar(20) NOT NULL,
    [UsersID] nvarchar(20) NOT NULL,
    [gmRACI] char(1) NOT NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    CONSTRAINT [PK_Groups_Members] PRIMARY KEY CLUSTERED ([GroupsID], [UsersID]),
    CONSTRAINT [CK_Groups_Members_RACI] CHECK ([gmRACI]='I' OR [gmRACI]='C' OR [gmRACI]='A' OR [gmRACI]='R')
);
END
GO

IF OBJECT_ID('QWS.Transactions_Groups_Members') IS NULL BEGIN
CREATE TABLE QWS.[Transactions_Groups_Members] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [Groups_MembersID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NULL,
    [GroupsID] nvarchar(20) NULL,
    [UsersID] nvarchar(20) NULL,
    [gmRACI] char(1) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL
);
END
GO

IF OBJECT_ID('QWS.TaskQ_Types') IS NULL BEGIN
CREATE TABLE QWS.[TaskQ_Types] (
    [TaskType] varchar(50) NOT NULL,
    [ProcName] sysname NOT NULL,
    [Description] varchar(200) NULL,
    [MaxAttempts] int NOT NULL CONSTRAINT [DF_TaskQ_Types_MaxAttempts] DEFAULT ((3)),
    [RetryMinutes] int NOT NULL CONSTRAINT [DF_TaskQ_Types_Retry] DEFAULT ((5)),
    [Enabled] bit NOT NULL CONSTRAINT [DF_TaskQ_Types_Enabled] DEFAULT ((1)),
    CONSTRAINT [PK_TaskQ_Types] PRIMARY KEY CLUSTERED ([TaskType])
);
END
GO

IF OBJECT_ID('QWS.TaskQ') IS NULL BEGIN
CREATE TABLE QWS.[TaskQ] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [TaskType] varchar(50) NOT NULL,
    [OrganisationsID] nvarchar(20) NULL,
    [Payload] nvarchar(max) NULL,
    [Priority] int NOT NULL CONSTRAINT [DF_TaskQ_Priority] DEFAULT ((5)),
    [RunAfter] datetime NOT NULL,
    [tqStatus] varchar(20) NOT NULL,
    [Attempts] int NOT NULL CONSTRAINT [DF_TaskQ_Attempts] DEFAULT ((0)),
    [ScheduleName] varchar(50) NULL,
    [RequestedBy] varchar(60) NULL,
    [Requested] datetime NOT NULL,
    [Started] datetime NULL,
    [Finished] datetime NULL,
    [Worker] varchar(100) NULL,
    [LastError] nvarchar(2000) NULL,
    [Result] nvarchar(max) NULL,
    CONSTRAINT [PK_TaskQ] PRIMARY KEY CLUSTERED ([ID]),
    CONSTRAINT [CK_TaskQ_Status] CHECK ([tqStatus]='Cancelled' OR [tqStatus]='Failed' OR [tqStatus]='Done' OR [tqStatus]='Running' OR [tqStatus]='Queued')
);
CREATE NONCLUSTERED INDEX [IX_TaskQ_Next] ON QWS.[TaskQ] ([tqStatus], [Priority], [RunAfter]) INCLUDE ([TaskType]);
END
GO

IF OBJECT_ID('QWS.TaskQ_Schedules') IS NULL BEGIN
CREATE TABLE QWS.[TaskQ_Schedules] (
    [ScheduleName] varchar(50) NOT NULL,
    [TaskType] varchar(50) NOT NULL,
    [Payload] nvarchar(max) NULL,
    [EveryMinutes] int NOT NULL,
    [NextRun] datetime NOT NULL,
    [Enabled] bit NOT NULL CONSTRAINT [DF_TaskQ_Schedules_Enabled] DEFAULT ((1)),
    [LastQueued] datetime NULL,
    CONSTRAINT [PK_TaskQ_Schedules] PRIMARY KEY CLUSTERED ([ScheduleName])
);
END
GO
