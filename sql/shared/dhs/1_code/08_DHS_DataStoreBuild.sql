-- Code: Procedure  DHS_DataStoreBuild  v1.1  Data Harvester: builds (or rebuilds) the data store and runs the validation
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
---------------------------------------------------------------------------------------------- 7. DHS_DataStoreBuild (Rab Bassi; changed: result columns on the store, runs the validation at the end)
CREATE OR ALTER PROCEDURE {[SchemaName]}.[DHS_DataStoreBuild]
	@inReportOwner			varchar(50)		,
	@inReportType			varchar(50)		,
	@inReportScope			varchar(50)		= null,
	@inCommand				varchar(50)     = null  --- specify REBUILDSTORE  to delete the data store
as
--- DataHub table build
--- Author : R Bassi (27/10/2017)
--- 10/11/2026  Rab / Claude  the store carries DataValidation / DataValidationStatus; ends by running DHS_BuildDataValidation
 
set nocount on

declare		@SQLCmd				varchar(max),
			@oReportOwner		varchar(50), 
			@oReportType		varchar(50), 
			@oReportScope		varchar(50), 
			@SourceTable		varchar(100), 
			@DHRAWColumnName	varchar(100), 
			@iDesiredTitle		varchar(100),
			@iDesiredType		varchar(100),
			@iDesiredLength		varchar(50),
			@DesiredDataType	varchar(50),
			@LastSourceTable	varchar(100),

			@DataStoreName		varchar(150),
			@SQLCmdline			varchar(max),
			@SQLReturnCode		int			,
			@SQLReturnText		varchar(max)	

select @oReportOwner=LTRIM(rtrim(@inReportOwner)), @oReportType=ltrim(rtrim(@inReportType)), @oReportScope=ltrim(rtrim(@inReportScope))

select @DataStoreName='{[SchemaName]}.DHS_AData_Store_' + @oReportOwner + '_' + @oReportType

--- check for REBUILDSTORE command processing 
if CHARINDEX('REBUILDSTORE', @inCommand )>0 BEGIN -- rebuild datastore command 
	select @SQLCmdline='drop table ' + @DataStoreName 
	exec {[SchemaName]}.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output 
END -- rebuild datastore command 

---- Check if datastore exists 
if not EXISTS (select name from sys.objects where name=@DataStoreName and type='u') BEGIN
	print 'creating table ' + @DataStoreName
	--- create the DHS_DataStore Table if it does not already exist
	select @SQLCmdline='create table ' + @DataStoreName + ' (LoadDate datetime, TransformDate datetime, ReportOwner varchar(50), ReportType varchar(50),  SourceTable varchar(100), SourceFileName varchar(200), SourceProcessDate	datetime)'
	exec {[SchemaName]}.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output 
end

--- drop table #ColumnNames

--- now get a list of columns that need to be added 
---drop table #ColumnNames

select	ReportOwner,SourceTable, ColumnType, ColumnNumber, DesiredTitle , DesiredType, DesiredLength 
into #ColumnNames
from (
	select ColumnType, min(ColumnNumber) as 'ColumnNumber',	ReportOwner, SourceTable, DesiredTitle,	DesiredType,	DesiredLength
	from 
	(
		select	distinct ColumnType, SourceColumnNumber as 'ColumnNumber', 'ReportOwner' as 'ReportOwner',	'DHS_ConfigDataColumnMap_System' as 'SourceTable',	DesiredTitle as 'DesiredTitle',		DesiredType,		DesiredLength
		from	{[SchemaName]}.DHS_ConfigDataColumnMap
		where	ForDataHub=1
		and		ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
		and		ColumnType='System'
		union
		select	distinct ColumnType, SourceColumnNumber as 'ColumnNumber', 'ReportOwner' as 'ReportOwner',	'DHS_ConfigDataColumnMap_Report' as 'SourceTable',	DesiredTitle as 'DesiredTitle',		DesiredType,		DesiredLength
		from	{[SchemaName]}.DHS_ConfigDataColumnMap
		where	ForDataHub=1
		and		ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
		and		ColumnType='Report'
		union
		select	DISTINCT 'CustomFields', FieldOrder as 'ColumnNumber',	'ReportOwner',						'DHS_ConfigCustomFields' as 'SourceTable',		replace(FieldName,' ','') as 'DesiredTitle',	FieldType,	FieldLength
		from	{[SchemaName]}.DHS_ConfigCustomFields
		where 	ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
	) as ResA
	group by ReportOwner, SourceTable, ColumnType, DesiredTitle,	DesiredType,	DesiredLength
) as RES1
where DesiredTitle not in (
	select	c.name
	from	sys.objects o
	join	sys.columns c on o.object_id=c.object_id
	where	o.type='U'
	and		o.name=@DataStoreName
	)
order by SourceTable desc,ColumnType, ColumnNumber

/*
select * from #ColumnNames
order by SourceTable desc,ColumnType, ColumnNumber
*/



---###
--- Now go through the list of columns that need setting up 
DECLARE		CSR_DataFieldsForTable CURSOR  
FOR			select		ReportOwner,	SourceTable,	DesiredTitle,		DesiredType,		DesiredLength 
			from		#ColumnNames
			order  by	ReportOwner, SourceTable desc, ColumnNumber,	DesiredTitle
			
OPEN CSR_DataFieldsForTable
FETCH NEXT FROM CSR_DataFieldsForTable INTO @oReportOwner, @SourceTable, @iDesiredTitle, @iDesiredType, @iDesiredLength
WHILE (@@FETCH_STATUS=0) BEGIN  -- read through Columns to be added

	select	@oReportOwner=		rtrim(@oReportOwner), 
			@SourceTable=		rtrim(@SourceTable) , 
			@iDesiredTitle=		rtrim(@iDesiredTitle), 
			@iDesiredType=		rtrim(@iDesiredType) , 
			@iDesiredLength=	rtrim(@iDesiredLength)


	select @DesiredDataType=
			case	when @iDesiredType='CHAR' OR 
						 @iDesiredType='Varchar'	then 'varchar(' + @iDesiredLength + ')'
					when @iDesiredType='INT'		then 'INT'
					when @iDesiredType='DATETIME'	then 'DATETIME'
					when @iDesiredType='DATE'		then 'DATETIME'
					when @iDesiredType='REAL'		then 'REAL'
					when @iDesiredType='Number'		then 'REAL'
					when @iDesiredType='Money'		then 'Money'
					else  'varchar(100)'
			END

	select @SQLCmdline='Alter Table ' + @DataStoreName + ' ADD ' + quotename(rtrim(@iDesiredTitle)) + ' ' + @DesiredDataType + ' null'   -- 1.1: a name like Update is a keyword
--- select '###>', @SQLCmdline
	exec {[SchemaName]}.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output 
--- select '###>', @SQLCmdline, 	@SQLReturnCode
	FETCH NEXT FROM CSR_DataFieldsForTable INTO @oReportOwner, @SourceTable, @iDesiredTitle, @iDesiredType, @iDesiredLength
END -- read through Columns to be added
CLOSE		CSR_DataFieldsForTable
DEALLOCATE	CSR_DataFieldsForTable

drop table #ColumnNames

--- the store keeps each row's validation result (warnings are loaded; rejected rows are not)
if COL_LENGTH(@DataStoreName, 'DataValidation') is null BEGIN
	select @SQLCmdline='alter table ' + @DataStoreName + ' add DataValidation varchar(2000) null, DataValidationStatus varchar(10) null'
	exec {[SchemaName]}.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output
END

--- check the raw data against the validation rules ({[SchemaName]}.DHS_ConfigValidationRules)
exec {[SchemaName]}.DHS_BuildDataValidation @inReportOwner=@inReportOwner, @inReportType=@inReportType
