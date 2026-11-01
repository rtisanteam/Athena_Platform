/*  AthenaCE - switchable auditing. Stops the MasterTriggers writing Transactions_ rows (for development),
    without disabling the triggers, which also generate every record's <Table>ID key.

    1. Keyword /System  Audit / All   kSelectedValue 0 = off, 1 = on      (created ON - production default since script 32)
       Optional per-table override:   Audit / <TableName>  e.g. Audit / Workbooks_Assignments = 1
    2. ACE.AuditEnabled(@TableName)   per-table keyword, else Audit/All, else on
    3. CodeStore  Trigger / Default_Transactions_MasterTrigger  v1.1  (v1.0 kept unchanged)
         - the four Transactions_ inserts run only when ACE.AuditEnabled('<table>') = 1
         - ID suffix cast widened from varchar(5) to varchar(20) (v1.0 produced '*' above 99,999 rows)
         - CREATE OR ALTER, so it can regenerate existing triggers
       Table scripts calling CodeStore_Manage 'GETCODE' with version 1 still get v1.0; pass 1.1 or NULL (latest).
    4. Every existing ACE *_MasterTrigger is regenerated from the latest template.

    Turn auditing off (development) with kSelectedValue = 0, or on again with 1:
        UPDATE ACE.Keywords SET kSelectedValue = 1
        WHERE  OrganisationsID = ACE.GETOrganisationID('GETID','/System') AND kCategoryName = 'Audit' AND kName = 'All';
    Safe to re-run (does not change the switch once it exists).
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
IF NOT EXISTS (SELECT 1 FROM ACE.Keywords WHERE OrganisationsID = @SysOrg AND kCategoryName = 'Audit' AND kName = 'All')
    INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
    VALUES (@SysOrg, @Active, 'Transactions_*', 'Audit', 'All', '1 = write Transactions_ archive rows, 0 = off', 1, 1, GETDATE(), 'System');
GO

CREATE OR ALTER FUNCTION ACE.AuditEnabled (@inTableName varchar(128))
RETURNS bit
AS
--[Owner Rtisan Ltd
--[Name     : ACE.AuditEnabled
--[Purpose  : 1 when MasterTriggers should archive changes to Transactions_<table>
--[Version 1.0  01/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @v real;
    SELECT TOP 1 @v = kSelectedValue
    FROM   ACE.Keywords
    WHERE  OrganisationsID = ACE.GETOrganisationID('GETID', '/System')
    AND    kCategoryName   = 'Audit'
    AND    kName IN (@inTableName, 'All')
    ORDER  BY CASE WHEN kName = @inTableName THEN 0 ELSE 1 END;
    RETURN CASE WHEN ISNULL(@v, 1) = 0 THEN 0 ELSE 1 END;
END
GO

DECLARE @code varchar(max) = 'CREATE OR ALTER TRIGGER {[SchemaName]}.{@TableName}_MasterTrigger
				
ON {[SchemaName]}.{@TableName}
AFTER INSERT, UPDATE, DELETE
AS
---[ Initial Trigger for tables to set the ID and call secondary trigger procedures
---[ Copyright (C) 2023 Rtisan 
---[ Version 1.0
---Change History 
---Version		Author		Date		Description
---v1.0			Rab			1/1/2023	Initial release		
---v1.1			Rab/Claude	1/11/2026	Transactions_ archive only when {[SchemaName]}.AuditEnabled() is on; ID suffix up to 20 chars

declare		@Cnt_Inserted				int,
			@Cnt_Deleted				int,
			@ActionType					varchar(10),
			@ActionDate					datetime,
			@ArchivefromTable			varchar(10),

			@ID							bigint,
			@{@TableName}ID				varchar(20),																		---# tablename 
			@Created					datetime,
			@CreatedBy					varchar(20),
			@Modified					datetime,
			@ModifiedBy					varchar(20),
			@AuditOn					bit			=	{[SchemaName]}.AuditEnabled(`{@TableName}`)

--- initilise the working variables
select		@ID								=		null,
			@{@TableName}ID					=		null,																	---# tablename 
			@Created						=		null,
			@CreatedBy						=		null,
			@Modified						=		null,
			@ModifiedBy						=		null,
			@ActionType						=		null,
			@ActionDate						=		null,
			@ArchivefromTable				=		null

set nocount		on 

--- Set Cursor to process all inserted and deleted records 
DECLARE {@TableName}_MasterTrig_SetID  CURSOR FOR																			---# tablename 
SELECT	ID,	{@TableName}ID																									---# tablename 
FROM	inserted 
union
SELECT	ID,	{@TableName}ID																									---# tablename 
FROM	deleted
where	ID not in (select ID from inserted)


OPEN {@TableName}_MasterTrig_SetID																							---# tablename 
  
FETCH NEXT FROM {@TableName}_MasterTrig_SetID																				---# tablename 
INTO			@ID,	@{@TableName}ID																						---# tablename 

--- move down the inserted table
WHILE @@FETCH_STATUS = 0  BEGIN  --- Set ID and update flag

	select	@Cnt_Inserted	=count(*)		from	inserted	where	ID	=	@ID
	select	@Cnt_Deleted	=count(*)		from	deleted		where	ID	=	@ID

	if	@Cnt_Deleted	=	0	and		@Cnt_Inserted>0 BEGIN --- new record

		-- get the RecordID
		select	@{@TableName}ID		=		{[SchemaName]}.GETUniqueID()														---# tablename 
		select	@{@TableName}ID		=		trim(@{@TableName}ID + cast(@ID as varchar(20)))									---# tablename 

		update	{@TableName}																								---# tablename   
		set		{@TableName}ID			=		@{@TableName}ID																---# tablename 
		where	ID					=		@ID

		--- Take the archive for the record
		select	@ActionType			=	`New`,																				---# change to `
				@ActionDate			=	getdate()

		if @AuditOn = 1
		insert into {[SchemaName]}.Transactions_{@TableName}																---# SchemaName tablename 
		select	@ActionType, @ActionDate, `inserted`,*																		---# change to `
		from	{[SchemaName]}.{@TableName}																					---# SchemaName tablename 
		where ID=@ID

		------ =========================================  Code for processing NEW record

	END --- new record

	if	@Cnt_Deleted	>	0	and		@Cnt_Inserted>0 BEGIN --- Updated record

		--- Take the archive for the record
		select	@ActionType				=	`Update`,																		---# change to `
				@ActionDate				=	getdate()
		
		if @AuditOn = 1
		insert into {[SchemaName]}.Transactions_{@TableName}																---# SchemaName tablename 
		select	@ActionType, @ActionDate, `deleted`,*																		---# change to `
		from	deleted
		where	ID=@ID

		if @AuditOn = 1
		insert into {[SchemaName]}.Transactions_{@TableName}																---# SchemaName tablename 
		select	@ActionType, @ActionDate, `inserted`,*																		---#change  to `
		from	{[SchemaName]}.{@TableName}																								---# SchemaName tablename 
		where ID=@ID

		------ =========================================  Code for processing UPDATE record

	END --- Updated record

	if	@Cnt_Deleted	>	0	and		@Cnt_Inserted=0 BEGIN --- delete record
		select	@ActionType		=	`Delete`,																				---# change to `
				@ActionDate		=	getdate()

		--- take Archive of record
		if @AuditOn = 1
		insert into {[SchemaName]}.Transactions_{@TableName}																---# SchemaName tablename 
		select	@ActionType, @ActionDate, `deleted`,*																		---# change to `
		from	deleted
		where ID=@ID
		------ =========================================  Code for processing DELETE record

	END --- delete record

	FETCH NEXT FROM {@TableName}_MasterTrig_SetID																			---# tablename 
	INTO			@ID,	@{@TableName}ID																					---# tablename 
END	--- Set ID and update flag
set nocount		off

CLOSE		{@TableName}_MasterTrig_SetID																					---# tablename 
DEALLOCATE	{@TableName}_MasterTrig_SetID																					---# tablename 


set nocount		off

',
        @out  varchar(max),
        @desc varchar(100) = 'Default trigger: sets <Table>ID; archives to Transactions_ when AuditEnabled';
IF NOT EXISTS (SELECT 1 FROM ACE.CodeStore WHERE OrganisationsID = ACE.GETOrganisationID('GETID','/System')
               AND CSCategory = 'Trigger' AND CSName = 'Default_Transactions_MasterTrigger' AND CSVersion = CAST(1.1 AS real))
    EXEC ACE.CodeStore_Manage 'ADD',    '/System', 'Trigger', 'Default_Transactions_MasterTrigger', 1.1, NULL, @desc, @code, @out OUT;
ELSE
    EXEC ACE.CodeStore_Manage 'UPDATE', '/System', 'Trigger', 'Default_Transactions_MasterTrigger', 1.1, NULL, @desc, @code, @out OUT;
GO

-- regenerate every ACE MasterTrigger from the latest template
DECLARE @tbl sysname, @tpl varchar(max), @sql nvarchar(max), @n int = 0;
EXEC ACE.CodeStore_Manage 'GETCODE', '/System', 'Trigger', 'Default_Transactions_MasterTrigger', NULL, NULL, NULL, NULL, @tpl OUT;
IF @tpl IS NULL OR @tpl NOT LIKE '%AuditEnabled%' BEGIN RAISERROR('Template v1.1 not found in CodeStore.', 16, 1); RETURN; END

DECLARE t CURSOR LOCAL FAST_FORWARD FOR
    SELECT OBJECT_NAME(parent_id) FROM sys.triggers
    WHERE  OBJECT_SCHEMA_NAME(parent_id) = 'ACE' AND name = OBJECT_NAME(parent_id) + '_MasterTrigger'
    ORDER  BY 1;
OPEN t; FETCH NEXT FROM t INTO @tbl;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', 'ACE'), '{@TableName}', @tbl);
    EXEC sp_executesql @sql;
    SET @n += 1;
    FETCH NEXT FROM t INTO @tbl;
END
CLOSE t; DEALLOCATE t;
DECLARE @audit real = (SELECT kSelectedValue FROM ACE.Keywords WHERE OrganisationsID = ACE.GETOrganisationID('GETID','/System') AND kCategoryName = 'Audit' AND kName = 'All');
PRINT CONCAT('Regenerated ', @n, ' MasterTriggers from template v1.1. Audit/All = ', @audit);
GO
