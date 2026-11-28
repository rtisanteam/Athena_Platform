-- Code: Procedure  DHS_ImportFile  v1.0  Data Harvester: imports a file (or the staged lines) into the data set's raw table by the column map
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER PROCEDURE {[SchemaName]}.[DHS_ImportFile]
	@inFileName				varchar(200),
	@inReportOwner			varchar(70)		= null,
	@inReportType			varchar(70)		= null,
	@inReportScope			varchar(70)		= null,
	@inPeriodStart			date			= null,
	@inPeriodEnd			date			= null,
	@inFieldsep				varchar(1)		='~',
	@inReportScopeKeyField	varchar(3)		='No',
	@inDataHeaderLine		int				= 1,
	@DebugMode				int				= 0,
	@DataPoint1Value		varchar(500)	=null,
	@DataPoint2Value		varchar(500)	=null,  
	@inFileQueuePath		varchar(100)	= 'C:\Temp\OutTrac\import',
	@inCommand				varchar(50)		= null,		--- BULKIMPORT: read the file from @inFileQueuePath with BULK INSERT (the scripted imports)
														--- otherwise: read the lines the portal staged in <raw table>_Temp (LineNumber, LineText)
	@inOrganisationID		nvarchar(20)	= null,		--- the organisation the data belongs to (written on every raw row)
	@inOrganisationName		nvarchar(200)	= null,
	@inDataDate				date			= null,		--- the date the data relates to (e.g. the extract or transaction date), given by the user
	@inFileDate				datetime		= null		--- the file's own date (last modified)

as
--- 20/11/2026  Rab / Claude  every raw row carries OrganisationsID, OrganisationName, SourceDataDate and SourceFileDate (system
---                            columns, also in the column map); the column check reports every mismatch and every missing
---                            column (it used to stop at the first), and a file that fails adds nothing to the column map.
--- 13/11/2026  Rab / Claude  @inCommand: BULKIMPORT reads the file as before; without it the header and data lines come from the
---                            staging table <raw table>_Temp that the portal filled ({[SchemaName]}.Data_Upload STAGE), split on @inFieldsep,
---                            so no bulk rights or file access are needed (and it works on Azure SQL). The table is dropped afterwards.
---                            An earlier import of the same file (ReportOwner, ReportType, SourceFileName) is replaced, not added to.

-----------------------------------------------------------------------------------------------------------------
--- DataHub Importer of variable column files   
--- Import file from source file folder and copies data to the RAW tables
---
--- 1) Source data files are deposited in a specific location SasDataHub\DataFiles
--- 2) They need to be in CSV format with a delimiter of ~
--- 3) The Import module will pick up source files analyse the header 
--- 4) Create a RAW Table for the RepType and template if it does not already exisit
--- 5) Import the data into the RAW table 
--- 6) Update the Master Column Map to list the row header that were imported
---
--- Referenced objects 
--- DHS_LogEvent						- Log messages of activity
--- DHS_AData_Raw_DataTemp_HeaderLine			- Temp table for Header of file to be imported
--- DHS_AData_Raw_DataTemp_DataLine			- Temp table for date in the file to be imported
--- DHS_LogDataProcessing				- Process status result 
---	DHS_ConfigDataColumnMap				- List of Fields imported from file to be imported
--- DHS_AData_Raw_Data_*						- Data from file to be imported

---
--- Author : R Bassi (27/10/2017)
-----------------------------------------------------------------------------------------------------------------
---  Date        Version     Author         Decription
--- ----------   -------     -----------    -----------------------------------------------------------------------
--- 10/01/2019   V2.0        R Bassi        Added documentation lines
--- 10/11/2026   V2.1        Rab / Claude   new RAW tables get DataValidation varchar(2000) and DataValidationStatus varchar(10) 



-----------------------------------------------------------------------------------------------------------------


set dateformat dmy
--- Declare the working variables 
declare	@oReportOwner					varchar(50),
		@oSourceFileName				varchar(500),
		@oReportType					varchar(50),
		@oReportScope					varchar(50),
		@oSourcePeriodStart				datetime, 
		@oSourcePeriodEnd				datetime, 
		@oSourceTable					varchar(100),
		@oSourceView					varchar(100),
		@oDataKey						varchar(200),
		@oSourceColumnNumber			int,
		@oSourceColumnName				varchar(500),
		@oSourceColumnType				varchar(50),
		@oSourceColumnLength			varchar(50),
		@oDHRAWColumnName				varchar(100),
		@oDHColumnName					varchar(100),
		@oTransformationTitle			varchar(100),

		@oForDataHub					bit,
		@oDesiredTitle					varchar(50),
		@oDeDuplicateField				varchar(50),
		@oDesiredType					varchar(10),
		@oDesiredLength					int,
		@oLoadIfNotNULL					varchar(10),
		@oForHubAutoDetect				varchar(50),

		--------------------------------------------
		@cForDataHubChk					int,
		@cForDataHub					bit,
		@cDesiredTitle					varchar(50),
		@cDeDuplicateField				varchar(50),
		@cDesiredType					varchar(10),
		@cDesiredLength					int,
		@cLoadIfNotNULL					varchar(10),
		@cForHubAutoDetect				varchar(50),

		--------------------------------------------  
		@ModuleName						varchar(50),
		@MSGPrefix						varchar(50),
		@MsgText						varchar(max),
		@ProcessDate					datetime,
		@inFile							varchar(200),
		@SQLCmd							varchar(max),
		@ProcessingDate					varchar(19),
		@ProcessRawRecords				int,
		
		@SQLAllCreateFieldList			varchar(max),
		@SQLNewFieldList				varchar(max),
		@SQLViewFieldList				varchar(max),
		@SQLAllFieldList				varchar(max),

		@InHeader						varchar(max),
		@InBlankColumnCounter			int,
		@WorkHeader						varchar(max),
		@ColCnt							int,
		@Cpos							int,
		@CheckFlag						varchar(100),
		@ErrorFlag						varchar(200),
		@ErrorCode						int,
		@ProcessFlag					varchar(100),
		@ReportOwnerChk					varchar(100),
		@SourceColumnNameCHK			varchar(500),
		@MaxColumnsCnt					int,
		@DesiredDataType				varchar(100),
		@ReportOwnerCreateRawFileFields varchar(1000),
		@ReportOwnerRawFileFields		varchar(1000),
		@ReportScopeKeyFieldValue		varchar(3),
		@ColumnMapRawFields				varchar(1000),
		@TotalFileRecords				bigint,
		@TotalRepTypeRAWRecords		bigint,

		@DataPoint1String			varchar(max) ,
		@DataPoint2String			varchar(max) 

 
select @DebugMode=5  ---- <<<<<<<<<<<<<<<<
set nocount on

--- Initilise Set some needed variables
select	@inReportScope			=REPLACE(ltrim(rtrim(@inReportScope)),' ','_'),
		@inReportType			=REPLACE(ltrim(rtrim(@inReportType)),' ','_'),
		@inReportOwner			=REPLACE(ltrim(rtrim(@inReportOwner)),' ','_'),
		@oSourceFileName		=ltrim(rtrim(@inFileName)), 
		@oSourcePeriodStart		=@inPeriodStart,
		@oSourcePeriodEnd		=@inPeriodEnd,

		@ModuleName				=OBJECT_NAME(@@PROCID),
		@MSGPrefix				='',
		@ErrorFlag				='',
		@ErrorCode				=0,
		@ProcessDate			=getdate(),
		---@inFile					=concat(rtrim(@inFileQueuePath),'\',rtrim(@inFileName)),
		@inFile					=concat(rtrim(@inFileQueuePath),'\',rtrim(@InReportOwner), '\', rtrim(@InReportType),'\', rtrim(@oSourceFileName)),
		@ReportOwnerCreateRawFileFields	=		'ProcessDate datetime, ReportOwner varchar(50), ReportType varchar(50), ReportScope varchar(50), SourceFileName varchar(200), SourcePeriodStart datetime, SourcePeriodEnd datetime, DataPoint1 varchar(500), DataPoint2 varchar(max),  ',
		@ReportOwnerRawFileFields		=		'ProcessDate, ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd, DataPoint1, DataPoint2, ',
		@ColumnMapRawFields				=		'ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd, DataPoint1, DataPoint2, SourceTable, SourceView, DataKey, SourceColumnNumber, SourceColumnName, SourceColumnType, SourceColumnLength, DHRAWColumnName, DHColumnName, ForDataHub, DesiredTitle, DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL',
		@TotalFileRecords		=0,
		@TotalRepTypeRAWRecords=0,
		@InBlankColumnCounter	=0

if @inReportScopeKeyField ='Yes'	select @ReportScopeKeyFieldValue	=	rtrim(@inReportScope)
else								select @ReportScopeKeyFieldValue		=	'%'

--- the organisation and dates every raw row carries (system columns; also added to an existing raw table)
--- 21/11/2026: and SourceRowNumber, the row the record was on in the file (as Excel numbers rows: the header is row 1);
--- the portal stages each record under that number. BULKIMPORT leaves it empty.
declare	@SysCreateFields	varchar(400)	= 'OrganisationsID nvarchar(20) null, OrganisationName nvarchar(200) null, SourceDataDate date null, SourceFileDate datetime null, SourceRowNumber int null, ',
		@SysFields			varchar(200)	= 'OrganisationsID, OrganisationName, SourceDataDate, SourceFileDate, ',
		@SysValues			nvarchar(800)	= concat(
			case when @inOrganisationID is null then 'null' else concat('N''', replace(@inOrganisationID, '''', ''''''), '''') end, ',',
			case when @inOrganisationName is null then 'null' else concat('N''', replace(@inOrganisationName, '''', ''''''), '''') end, ',',
			case when @inDataDate is null then 'null' else concat('''', convert(varchar(10), @inDataDate, 23), '''') end, ',',
			case when @inFileDate is null then 'null' else concat('''', convert(varchar(23), @inFileDate, 126), '''') end, ','),
		@MissingCols		int

--- set the file format 
select  @oReportType=@inReportType, @oReportOwner=rtrim(@inReportOwner), @oReportScope=rtrim(@inReportScope)
select 	@oSourceTable			=CONCAT('{[SchemaName]}.DHS_AData_Raw_Data_',concat(RTRIM(@oReportOwner),'_',rtrim(@oReportType)))
select	@oSourceView			=CONCAT('{[SchemaName]}.DHS_AllData_Data_View_',concat(RTRIM(@oReportOwner),'_',rtrim(@oReportType)))

--- write processing the info to the log
select @MsgText='=== --------------------------------------------------------------------------- '
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText


--- write processing the info to the log
select @MsgText='=== Processing File: ' + @inFileName
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText

--- write processing the info to the log
select @MsgText='--- Initilise Set some needed variables'
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText


--- write processing the info to the log
select @MsgText=concat('--- Processing File:',@inFileName,
				' ReportOwner:',rtrim(@oReportOwner),
				' ReportType:',rtrim(@oReportType),
				' ReportScope:', rtrim(@oReportScope),
				' Period:',	rtrim( CONVERT(varchar(10), @inPeriodStart,	120)),
				'/',		rtrim( CONVERT(varchar(10), @inPeriodEnd,	120)),
				' RAWDestination:' + @oSourceTable ,
				' Full path:',@InFile,
				'ReportScopeKeyFieldValue:',rtrim(@ReportScopeKeyFieldValue) )
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText

--- write processing the info to the log
select @MsgText='--- Drop the old RAW headerline working tables'
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText

--- Drop the old RAW headerline working tables
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_HeaderLine' and s.name		=	'{[SchemaName]}')   drop  table {[SchemaName]}.DHS_AData_Raw_DataTemp_HeaderLine
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_DataLines' and s.name		=	'{[SchemaName]}')   drop  table {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines

--- put in place the record into the Processlog to show we started processing a file -------------------------------------------------------------------------
select @ProcessingDate=convert(varchar(19), getdate(),109)
select @SQLCmd='insert into {[SchemaName]}.DHS_LogDataProcessing ('  + RTRIM(@ReportOwnerRawFileFields) + 
						'ProcessStatus, FileRecords, FileRawRecords) ' +
					' select '''+ rtrim(@ProcessingDate) + ''',''' + rtrim(@oReportOwner) + ''','''+ rtrim(@oReportType) + ''',''' + rtrim(@oReportScope) +  ''','''+  rtrim(@oSourceFileName) +''',''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + ''',''' +  rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) + ''' ,' 
if @DataPoint1Value is not null select @DataPoint1String='''' + rtrim(@DataPoint1Value) + ''','
ELSE select @DataPoint1String = 'null,'

if @DataPoint2Value is not null select @DataPoint2String='''' + rtrim(@DataPoint2Value) + ''','
ELSE select @DataPoint2String = 'null,'

--- add it to the sql command like 
select @SQLCmd = @SQLCmd + @DataPoint1String
select @SQLCmd = @SQLCmd + @DataPoint2String
select @SQLCmd=@SQLCmd + '-99,-99, -99'
																																																																		
exec (@SQLCmd) 			
-- write processing the info to the log
select @MsgText='--- Writing DataProcessing Event place holder SQLCMD:' + @SQLCmd
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText


-----------------------------------------------------------------   Get the header from the file   ----------------------------------------------------------
--- get the first line of the files which is assumed to be a column header line 
--- write processing the info to the log
select @MsgText='--- create the raw headerline table '
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText


--- create the raw headerline table 
create table {[SchemaName]}.DHS_AData_Raw_DataTemp_HeaderLine (HeaderNames varchar(max));
-- build bcp command to bcp in the first line of the file 

--- write processing the info to the log
select @MsgText='--- Import from file to temp headerline table from '+  rtrim(@InFile) 
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText


if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) > 0 BEGIN --- read the header from the file
	select @SQLCmd='bulk insert {[SchemaName]}.DHS_AData_Raw_DataTemp_HeaderLine from ''' + rtrim(@inFile) + ''' with (FirstRow = ' + cast(@inDataHeaderLine as varchar(4)) + ' , LastRow = ' + cast(@inDataHeaderLine as varchar(4)) + ', FieldTerminator = ''' + @inFieldsep +''', RowTerminator = ''\n'')'
END
ELSE BEGIN --- read the header from the lines the portal staged
	if OBJECT_ID(@oSourceTable + '_Temp') is null BEGIN
		select @ErrorCode=50001, @ErrorFlag='ERR No staged lines in ' + @oSourceTable + '_Temp (upload the file first, or use @inCommand=BULKIMPORT)'
		exec {[SchemaName]}.DHS_LogEvent @MsgSource=@ModuleName, @MsgLevel=1, @MsgText=@ErrorFlag
		raiserror('%s', 16, 1, @ErrorFlag)
		return 1
	END
	select @SQLCmd='insert into {[SchemaName]}.DHS_AData_Raw_DataTemp_HeaderLine (HeaderNames) select LineText from ' + @oSourceTable + '_Temp where LineNumber = ' + cast(@inDataHeaderLine as varchar(4))
END

--- write the info to the log
select @MsgText='--- Bulk Insert Header SQLCmd:' + @SQLCmd
exec {[SchemaName]}.DHS_LogEvent @MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
--- Execute the bcp command
exec (@SQLCmd)


-- Okay now the raw table contains the header line , now we need to relabel the headlines to valid DB columns names
select	@InHeader=rtrim(HeaderNames)
from	{[SchemaName]}.DHS_AData_Raw_DataTemp_HeaderLine

-----------------------------------------------------------------   Process headerline from the file   ----------------------------------------------------------
-- Replace characters that are not ro be permitted in the header
-- removed as column header may have a leading or training blank - wee now be done later        select 	@InHeader=replace(@InHeader,' ','_') 
select	@InHeader=replace(@InHeader,'.','')
select	@InHeader=replace(@InHeader,'-','')	
select	@InHeader=replace(@InHeader,':','')	
select	@InHeader=replace(@InHeader,'á','')	
select	@InHeader=replace(@InHeader,'(','')	
select	@InHeader=replace(@InHeader,')','')	
select	@InHeader=replace(@InHeader,'[','')	
select	@InHeader=replace(@InHeader,']','')	
select	@InHeader=replace(@InHeader,'/','')	
select	@InHeader=replace(@InHeader,'?','')	
select	@InHeader=replace(@InHeader,'"','')	
select	@InHeader=replace(@InHeader,'#','')	
select	@InHeader=replace(@InHeader,'!','')	
select	@InHeader=replace(@InHeader,'+','')	
select	@InHeader=replace(@InHeader,'#','')	
select	@InHeader=replace(@InHeader,'''','')	
select	@InHeader=replace(@InHeader,'ÔÇé','')	
select	@InHeader=replace(@InHeader,'ª','')
select	@InHeader=replace(@InHeader,'ÔÇÖ','')
select	@InHeader=replace(@InHeader,'ÔÇô','')
select	@InHeader=replace(@InHeader,',','')
select	@InHeader=replace(@InHeader,'á','')
select	@InHeader=replace(@InHeader,'û','')
select	@InHeader=replace(@InHeader,'Æ','')
select	@InHeader=replace(@InHeader,'IÆm','')
select	@InHeader=replace(@InHeader,0X09,'')
select	@InHeader=replace(@InHeader,0X0A,'')
select	@InHeader=replace(@InHeader,':','_')
select	@InHeader=replace(@InHeader,'?','')

--- write the info to the log
select @MsgText='--- @Inheader=' + @InHeader
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

if substring(@inHeader,1,3)='n++' select	@InHeader=rtrim(substring(@InHeader,4,len(@InHeader)))

--- write the info to the log
select @MsgText='--- @Inheader=' + @InHeader
exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
  
select @WorkHeader=trim(@InHeader), @Colcnt=0, @ErrorFlag=null, @ProcessFlag='', 
					@DesiredDataType='', @SQLAllCreateFieldList='', @SQLNewFieldList='', @SQLViewFieldList='', @SQLAllFieldList=''

-- now build the column name in @SQLBuildImportDataTable
WHILE	len(@WorkHeader)>0 AND @ErrorCode in (0, 100) BEGIN -- break out the headerline (100 = a column mismatch: carry on, to report them all)
	
	--- debug select '>>>>>',  len(@WorkHeader) , Len(@InHeader), @WorkHeader, @InHeader
	select @Cpos=charindex(@inFieldsep,@WorkHeader), @Colcnt=@Colcnt+1, @CheckFlag=null
	select @oSourceColumnNumber=@ColCnt
		
	if @Cpos>0 BEGIN --- there are multiple field names left in the workheader
		select	@oSourceColumnName		= replace(trim(substring(@WorkHeader,1,@Cpos-1)),' ','_'), 
				@WorkHeader	= trim(substring(@WorkHeader,@Cpos+1,len(@Inheader)))
	END --- there are multiple field names left in the workheader
	ELSE BEGIN --- This is the last fieldname
		select	@oSourceColumnName		= replace(trim(@WorkHeader),' ','_'), @WorkHeader	= ''
	END --- This is the last fieldname

	if @oSourceColumnName='' BEGIN -- Column name not found 
		--- could not see a column name - so set it as Blank column number
		select @InBlankColumnCounter=@InBlankColumnCounter+1
		select @oSourceColumnName=CONCAT('BlankColumn', ltrim(rtrim(cast(@InBlankColumnCounter as varchar(5)))))
		---select @ErrorCode=102, @ErrorFlag='*** No Column name found Column Number:' + CAST(@ColCnt as varchar(6))

	END -- Column name not found 


	--- --- change any disallowed characters
	---select @oSourceColumnName=REPLACE(@oSourceColumnName,',','_')
	


	select	@oDHRAWColumnName	=concat('C',format(@Colcnt, '00000'))
	--- Make a note of this field name 
	select	@oDataKey			=concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName)

	--- check if this reportowner and reporttype is already known in the column map
	select	@ReportOwnerChk	=ReportOwner
	from	{[SchemaName]}.DHS_ConfigDataColumnMap 
	where	ReportOwner		=@oReportOwner
	and		ReportType		=@oReportType
	and		ReportScope		like @ReportScopeKeyFieldValue
	and		ColumnType		='Report'

	select @DesiredDataType=
		case 
			when	@oDesiredType='money'								then	'money'
			when	@oDesiredType='datetime'							then	'datetime'
			when	@oDesiredType='number'								then	'float'
			when	@oDesiredType='integer'								then	'int'
			when	@oDesiredType='char'	and @oDesiredLength>4000	then	'varchar(' + rtrim(cast(@oDesiredLength as varchar(4))) + ')'
			when	@oDesiredType='char'								then	'varchar(max)' 
			else  'varchar(max)' 
		END
	
	select	@SQLAllCreateFieldList	=concat(@SQLAllCreateFieldList,		' [' , rtrim(@oDHRAWColumnName), '] varchar(max),')
	select	@SQLAllFieldList		=concat(@SQLAllFieldList,			' [' , rtrim(@oDHRAWColumnName), '],')

	select	distinct @cForDataHubChk=count(*)
	from	{[SchemaName]}.DHS_ConfigDataColumnMap
	where	ReportOwner			=@oReportOwner
	and		ReportType			=@oReportType
	and		SourceColumnName	=@oSourceColumnName
	and		ForDataHub=1

	select  @cForHubAutoDetect=
	case 
		when @cForDataHubChk=1	then	'AUTO Matched'
		when @cForDataHubChk>1	then	'NO distict matches (>1) '
		else							'NO matches'
	end

	if @cForHubAutoDetect='AUTO Matched' BEGIN --- field has been automatched 

		--- get the automatched values
		select	distinct	@cForDataHub=ForDataHub,		@cDesiredTitle=DesiredTitle,		@cDeDuplicateField=DeDuplicateField,
							@cDesiredType=DesiredType,		@cDesiredLength=DesiredLength
		from	{[SchemaName]}.DHS_ConfigDataColumnMap
		where	ReportOwner			=@oReportOwner
		and		ReportType			=@oReportType
		and		SourceColumnName	=@oSourceColumnName
		and		ForDataHub=1
		--- automatched values have been set
	END --- field has been automatched 
	ELSE BEGIN --- field was NOT able to be automatched 
		--- set the default values 
		select @cForDataHub	=0,	@cDesiredTitle=@oSourceColumnName,	@cDesiredType='varchar',	@cDesiredLength	='8000'
	END --- field was NOT able to be automatched 


	--- set the output variables
	select	@oForDataHub=@cForDataHub, @oDesiredTitle=@cDesiredTitle,  @oDeDuplicateField=@cDeDuplicateField, @oDesiredType=@cDesiredType, 
			@oDesiredLength=@cDesiredLength, @oLoadIfNotNULL=@cLoadIfNotNULL, @oForHubAutoDetect=@cForHubAutoDetect

	if @ProcessFlag<>'NewRepType' AND @ReportOwnerChk is not null BEGIN --- This is not a new RepType so check if the column matches 

		--- This is an exisitng RepType 
		if	@ProcessFlag ='' BEGIN --- prime vars first time arround
			select @ProcessFlag='ExistingRepType'
		END--- prime vars first time arround

		--- check if this field key matches an existing column
		select	@SourceColumnNameChk=SourceColumnName
		from	{[SchemaName]}.DHS_ConfigDataColumnMap 
		where	ReportOwner			=@oReportOwner
		and		ReportType			=@oReportType
		and		ReportScope			like @ReportScopeKeyFieldValue
		and		SourceColumnNumber =@oSourceColumnNumber
		and		ColumnType		='Report'


		select	@MaxColumnsCnt=max(SourceColumnNumber)
		from	{[SchemaName]}.DHS_ConfigDataColumnMap 
		where	ReportOwner		=@oReportOwner
		and		ReportType		=@oReportType
		and		ReportScope		like @ReportScopeKeyFieldValue
		and		ColumnType		='Report'



		if @oSourceColumnNumber>@MaxColumnsCnt BEGIN --- this is a new column for a existing RepType

			--- write processing the info to the log
			select @MsgText='--- Existing RepType, File and DB Check - New Column, Add to the Data Map Column: ' + @oSourceColumnName
			exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
	
					
			--- Add this field to the Data Map (not when the file has already failed the check: it is not imported)
			if @ErrorCode = 0
			insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,	ReportType,		ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)
			select									'Report',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect

				--- build the command to add new fields 
				select	@SQLNewFieldList		=concat(@SQLNewFieldList,	' [' , rtrim(@oDHRAWColumnName), '] varchar(max),')
		END --- this is a new column for a existing RepType
		ELSE BEGIN -- Check if this column matches the previous imported column

			if	@SourceColumnNameChk is null OR @SourceColumnNameChk<>@oSourceColumnName BEGIN -- This field does not match previous imports
				select @ErrorCode=100, @ErrorFlag='*** File and DB Check - column mismatch : Column '+ rtrim(CAST(@Colcnt as varchar(5))) + ' in file is ' +  RTRIM(@oSourceColumnName) + ' but in DB is ' + rtrim(cast(@SourceColumnNameChk as varchar(max))) 
				--- write the info to the log
				select @MsgText=@ErrorFlag
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=1, @MsgText=@MsgText

				--- write the info to the log
				select @ErrorCode=100, @ErrorFlag='*** File and DB Check - column mismatch :  in file is ' +  RTRIM(@oSourceColumnName) + ' but in DB is ' + rtrim(cast(@SourceColumnNameChk as varchar(max))) 
				select @MsgText=@ErrorFlag
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=1, @MsgText=@MsgText

				--- write the info to the log
				select @ErrorCode=100, @ErrorFlag='*** File and DB Check - in DB is ' + rtrim(cast(@SourceColumnNameChk as varchar(max))) 
				select @MsgText=@ErrorFlag
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=1, @MsgText=@MsgText



			END --- There is a column mismatch
			ELSE BEGIN --- the field is already known
				select @MsgText='--- File and DB Check - column pre-matched : Column '+ rtrim(CAST(@Colcnt as varchar(5))) + ' is ' +  RTRIM(@oSourceColumnName) + ' mateched DB ' + @SourceColumnNameChk
				--- write the info to the log
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
			END --- the field is already known
		END -- Check if this column matches the previous imported column
	END --- This is not a new RepType so check if the column matches 
	ELSE BEGIN -- this is a new RepType so process columns

		if	@ProcessFlag ='' BEGIN --- prime vars first time arround
			select @ProcessFlag='NewRepType'
		END--- prime vars first time arround


		--- Add this field to the Data Map
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'Report',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 
			
		select @ErrorCode=@@ERROR
		if @ErrorCode<>0 Begin
			select @ErrorFlag='*** New RepType: Unable to add new column to column map ' + rtrim(@oSourceFileName) +' Source Column:'+ rtrim(@oSourceColumnName) + ' (Number:' + CAST(@oSourceColumnNumber as varchar(6)) + ')'
			--- write processing the info to the log
			select @MsgText=@ErrorFlag
			exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END 
		ELSE BEGIN
			--- write processing the info to the log
			select @MsgText='--- New RepType: File and DB Check - New Column, Add to the Data Map Column: ' +  @oSourceColumnName +' (====' + cast(@ColCnt as varchar(5)) +')'
			exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END
		
		select @SQLNewFieldList = concat(@SQLNewFieldList,		' [' , rtrim(@oDHRAWColumnName), '] varchar(max),')

	END -- this is a new RepType so process columns

END -- break out the headerline

--- 20/11/2026: columns the data set has that the file does not (the check above only sees the file's columns)
if @ProcessFlag = 'ExistingRepType' and @ErrorCode in (0, 100) BEGIN
	select @MissingCols = count(*) from {[SchemaName]}.DHS_ConfigDataColumnMap
	where  ReportOwner = @oReportOwner and ReportType = @oReportType and ReportScope like @ReportScopeKeyFieldValue
	and    ColumnType = 'Report' and SourceColumnNumber > @Colcnt
	if @MissingCols > 0 BEGIN
		declare @MissingMsg varchar(max)
		select @MissingMsg = string_agg(cast(concat('*** File and DB Check - missing column : Column ', SourceColumnNumber, ' (', SourceColumnName, ') is in the DB but not in the file') as varchar(max)), '|')
		from   {[SchemaName]}.DHS_ConfigDataColumnMap
		where  ReportOwner = @oReportOwner and ReportType = @oReportType and ReportScope like @ReportScopeKeyFieldValue
		and    ColumnType = 'Report' and SourceColumnNumber > @Colcnt
		declare @OneMsg varchar(1000)
		declare csrMissing cursor local fast_forward for select value from string_split(@MissingMsg, '|')
		open csrMissing fetch next from csrMissing into @OneMsg
		while @@FETCH_STATUS = 0 BEGIN
			exec {[SchemaName]}.DHS_LogEvent @MsgSource=@ModuleName, @MsgLevel=1, @MsgText=@OneMsg
			fetch next from csrMissing into @OneMsg
		END
		close csrMissing deallocate csrMissing
		select @ErrorCode = 100, @ErrorFlag = '*** File and DB Check - missing columns'
	END
END
----------------------------------------------------------------------------------------------------------

if @ErrorCode=0 BEGIN ---  import the data into the raw table DHS_AData_Raw_DataTemp_DataLines
	---build the raw data table
	--- write processing the info to the log
	select @MsgText='--- Create table {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines'
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, @MsgLevel=3, @MsgText=@MsgText


	select @SQLCmd='Create table {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines (' + SUBSTRING(@SQLAllCreateFieldList, 1, LEN(@SQLAllCreateFieldList)-1) + ' )'

	exec (@SQLCmd) 

	--- write the info to the log
	select @MsgText='--- Create RAW file Error=' + rtrim(@@ERROR) + ' : @SQLCmd=' + @SQLCmd
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText


	--- write the info to the log
	select @MsgText='--- Now BCP the data in from the file into the Raw data table'
	select @MsgText=@MsgPrefix + @MsgText
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText


	--- Now BCP the data in from the file into the Raw data table
	if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) > 0
		select @SQLCmd='bulk insert {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines from ''' + rtrim(@InFile) + ''' with (FirstRow = ' + cast(@inDataHeaderLine+1 as varchar(4)) + ' , FieldTerminator = ''' + @inFieldsep + ''', RowTerminator = ''\n'');'
	ELSE BEGIN --- the staged lines, split on the separator as BULK INSERT does: empty values are NULL, the last column takes any extra fields
		declare @StagedCols varchar(max), @StagedVals varchar(max), @StagedN int
		select	@StagedN	= count(*),
				@StagedCols	= string_agg(cast(quotename(name) as varchar(max)), ',') within group (order by column_id)
		from	sys.columns where object_id = object_id('{[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines')
		select	@StagedVals	= string_agg(cast(case when column_id < @StagedN
											then concat('max(case when s.ordinal = ', column_id, ' then nullif(s.value, '''') end)')
											else concat('nullif(string_agg(case when s.ordinal >= ', column_id, ' then s.value end, ''', @inFieldsep, ''') within group (order by s.ordinal), '''')') end
										as varchar(max)), ',') within group (order by column_id)
		from	sys.columns where object_id = object_id('{[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines')
		--- the row number in the file: the line number the portal staged the record under
		exec ('alter table {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines add SourceRowNumber int null')
		select @StagedCols = @StagedCols + ',SourceRowNumber', @StagedVals = @StagedVals + ',t.LineNumber'
		select @SQLCmd='insert into {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines (' + @StagedCols + ') select ' + @StagedVals +
					   ' from ' + @oSourceTable + '_Temp t cross apply string_split(t.LineText, ''' + @inFieldsep + ''', 1) s' +
					   ' where t.LineNumber > ' + cast(@inDataHeaderLine as varchar(4)) + ' group by t.LineNumber'
	END
	--- write the info to the log
	select @MsgText='--- Bulk Insert RAW Data SQLCmd:' + @SQLCmd
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText


	--- Execute the bcp command
	exec (@SQLCmd) 
	if @@ERROR>0 BEGIN --- bulk command error
		select @ErrorCode=@@ERROR, @ErrorFlag=@@ERROR
		--- write the info to the log
		select @MsgText='*** Import data into RAW data SQLCmd:' + @SQLCmd
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag
	END --- bulk command error
	--- BULK INSERT has no row numbers: the column is there, empty, so the copy below is the same for both routes
	if COL_LENGTH('{[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines', 'SourceRowNumber') is null
		exec ('alter table {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines add SourceRowNumber int null')

END ---  import the data into the raw table {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines

if @ErrorCode=0 BEGIN --- Copy data from Import RAW to RepType Raw
	
	---- first make sure the RepType Raw table exists already----------------------------------------------------------------
	--select @CheckFlag=''
	--select @CheckFlag=name from sys.objects where name=RTRIM(@oSourceTable)
	if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	RTRIM(SUBSTRING(@oSourceTable,CHARINDEX('.',@oSourceTable)+1,999)) and s.name		=	'{[SchemaName]}')   
		select @CheckFlag='Exisits' ELSE Select @CheckFlag=NULL
	
	if @Checkflag is NULL BEGIN --- create the RepType RAW table
		--- write the info to the log
		select @MsgText='--- create the RepType RAW table'
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag

		select @SQLCmd='Create table ' + RTRIM(@oSourceTable) +' (' + rtrim(@ReportOwnerCreateRawFileFields) + ' ' + @SysCreateFields + substring(@SQLAllCreateFieldList, 1 , len(@SQLAllCreateFieldList)-1) + ', DataValidation varchar(2000) null, DataValidationStatus varchar(10) null)'
		--- write the info to the log
		select @MsgText='--- Create RepType RAW table SQLCmd:' + @SQLCmd
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		--- Execute the bcp command
		exec (@SQLCmd) 

		--- Initilise the column map fields for the processing data 

		select	@oSourceColumnName='ReportOwner', @oDesiredType='varchar', @oDesiredLength=50, @ColCnt=1 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		/*
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap	(	ColumnType, ReportOwner,		ReportType,		ReportScope,	SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub, DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength)		
		select									'System',	@oReportOwner,		@oReportType,	@oReportScope,	@oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		@oDesiredType,			@oDesiredLength,	@oDHRAWColumnName,		@oDHColumnName,	0,			@oDesiredTitle,		null,				@oDesiredType,	@oDesiredLength
		*/		--- Add this field to the Data Map
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 





		select	@oSourceColumnName='ReportType', @oDesiredType='varchar', @oDesiredLength=50, @ColCnt=2 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='SourceFileName', @oDesiredType='varchar', @oDesiredLength=100, @ColCnt=3 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='SourcePeriodStart', @oDesiredType='datetime', @oDesiredLength=0, @ColCnt=4
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='SourcePeriodEnd', @oDesiredType='datetime', @oDesiredLength=0, @ColCnt=5 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='DataPoint1', @oDesiredType='varchar', @oDesiredLength=300, @ColCnt=6 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 
		
		select	@oSourceColumnName='DataPoint2', @oDesiredType='varchar', @oDesiredLength=300, @ColCnt=7 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into {[SchemaName]}.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		
		--- 13/11/2026: the System rows are added each time the raw table is created; keep the first of each (with any
		--- settings made since) so dropping and re-importing a data set does not list them twice
		;with dup as (select ID, rn = row_number() over (partition by DataKey order by ID) from {[SchemaName]}.DHS_ConfigDataColumnMap
		              where ReportOwner = @oReportOwner and ReportType = @oReportType and ColumnType = 'System')
		delete dup where rn > 1

	END --- create the Suplpier RAW table

--print '--->' + @SQLNewFieldList
	if @ProcessFlag='ExistingRepType' AND @SQLNewFieldList<>'' BEGIN --- add columns to RepType RAW table
		--- write the info to the log
		select @MsgText='--- add columns to RepType RAW table ' + @SQLNewFieldList
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		--- Add any new Columns to the suppier raw table 
		select @SQLCmd='Alter table ' + RTRIM(@oSourceTable) + ' ADD ' + substring(@SQLNewFieldList, 1 , len(@SQLNewFieldList)-1)
		--- write the info to the log
		select @MsgText=@MsgPrefix + 'Add columns to RepType Raw table SQLCmd:' + @SQLCmd
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		--- Execute the bcp command
		exec (@SQLCmd) 

	END --- add columns to RepType RAW table

	--- 20/11/2026: the organisation and date columns, on a raw table made before they existed, and in the column map
	if COL_LENGTH(@oSourceTable, 'SourceDataDate') is null BEGIN
		select @SQLCmd = 'alter table ' + @oSourceTable + ' add ' + left(@SysCreateFields, len(@SysCreateFields) - 1)
		exec (@SQLCmd)
	END
	if COL_LENGTH(@oSourceTable, 'SourceRowNumber') is null BEGIN
		select @SQLCmd = 'alter table ' + @oSourceTable + ' add SourceRowNumber int null'
		exec (@SQLCmd)
	END
	insert into {[SchemaName]}.DHS_ConfigDataColumnMap (ColumnType, ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd, SourceView, SourceTable,
				DataKey, SourceColumnNumber, SourceColumnName, SourceColumnType, SourceColumnLength, DHRAWColumnName, DHColumnName, ForDataHub, DesiredTitle,
				DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL, ForHubAutoDetect)
	select	'System', @oReportOwner, @oReportType, @oReportScope, @oSourceFileName, @oSourcePeriodStart, @oSourcePeriodEnd, @oSourceView, @oSourceTable,
			concat(rtrim(@oReportOwner), '_', rtrim(@oReportType), '_', s.Col), s.Num, s.Col, 'Char', 8000, s.Col, null, 1, s.Col,
			null, s.DType, s.DLen, null, 'NO matches'
	from	(values ('OrganisationsID', 8, 'varchar', 20), ('OrganisationName', 9, 'varchar', 200), ('SourceDataDate', 10, 'datetime', 0), ('SourceFileDate', 11, 'datetime', 0), ('SourceRowNumber', 12, 'int', 0)) s (Col, Num, DType, DLen)
	where	not exists (select 1 from {[SchemaName]}.DHS_ConfigDataColumnMap m where m.ReportOwner = @oReportOwner and m.ReportType = @oReportType
						and m.DataKey = concat(rtrim(@oReportOwner), '_', rtrim(@oReportType), '_', s.Col))

	---- now copy the data across----------------------------------------------------------------------------------------------------

	--- First delete any records from this file in the RepType RAW table 

	--- 13/11/2026: by file name, so importing the same file again replaces it (the old test compared ReportScope = '%'
	--- and so never deleted anything; every re-import added a second copy)
	select @SQLCmd='delete from ' + @oSourceTable + ' where ReportOwner=''' + rtrim(@oReportOwner) +
			''' and ReportType=''' + RTRIM(@oReportType) +
			''' and SourceFileName=''' + replace(RTRIM(@oSourceFileName), '''', '''''') + ''''

	--- write the info to the log
	select @MsgText='--- Delete previous records in RepType Raw table SQLCmd:' + @SQLCmd
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
	--- Execute the bcp command
	exec (@SQLCmd) 
---print @SQLCmd

	--- Now delete the blank rows that may have got pulled in fromthe raw file
	select @SQLCmd='delete from {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines where ' + substring(@SQLAllFieldList,1,CHARINDEX(',',@SQLAllFieldList)-1) + ' is null'
	--- 20/11/2026: the staged rows (portal upload) are in the column map order, so the first column can be empty in a real
	--- row: only a row with every column empty is blank
	if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) = 0
		select @SQLCmd='delete from {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines where coalesce(' + SUBSTRING(@SQLAllFieldList,1,LEN(@SQLAllFieldList)-1) + ', null) is null'

	--- write the info to the log
	select @MsgText='--- Delete null rows in RAW import table SQLCmd:' + @SQLCmd
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
	--- Execute the bcp command
		exec (@SQLCmd) 

	select @TotalFileRecords=COUNT(*) from {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines
		--- Now copy the records from this file 
	select @SQLCmd='insert into ' + @oSourceTable +' (' +  @ReportOwnerRawFileFields + @SysFields + SUBSTRING(@SQLAllFieldList,1,LEN(@SQLAllFieldList)-1) + ', SourceRowNumber)' +
				 ' select '''+ rtrim(@ProcessingDate) + ''',''' + rtrim(@oReportOwner) + ''','''+ rtrim(@oReportType) + ''',''' +  rtrim(@oReportScope) + ''',''' +  rtrim(@oSourceFileName) +''',''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + ''',''' +  rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) + ''',' +
							+ @DataPoint1String + @DataPoint2String + @SysValues +
							SUBSTRING(@SQLAllFieldList,1,LEN(@SQLAllFieldList)-1) +', SourceRowNumber  from {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines'
	--- write the info to the log
	select @MsgText=@MsgPrefix + '--- Copy records from Import Raw to RepType RAW : ' + @SQLCmd
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
	--- Execute the bcp command
	exec (@SQLCmd) 
	select @ErrorCode=@@ERROR

	

	if @ErrorCode<>0 BEGIN --- Error copying records
		--- write the info to the log
		select @ErrorFlag='ERR Error copying record from Import to RepType RAW ' + RTRIM(@oSourceFileName) + ' Target '+  @oSourceTable
		select @MsgText=@MsgPrefix + ' '+ @ErrorFlag
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		select @SQLCmd='update	{[SchemaName]}.DHS_LogDataProcessing ' + 
						'set	ProcessStatus=' + rtrim(cast(@ErrorCode as varchar(6))) + ','+ 
								'FileRecords='+ rtrim(cast(@TotalFileRecords as varchar(6))) + ', ' +   
								'FileRawRecords=' + rtrim(cast(@TotalRepTypeRAWRecords as varchar(6))) + ','  + 
								'Comments=''' + rtrim(@ErrorFlag)   +'''' + 
						' where ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
						' and	ReportOwner=''' + rtrim(@oReportOwner) + '''' +
						' and	ReportType=''' + rtrim(@oReportType) + '''' + 
						' and	ReportScope=''' + rtrim(@ReportScopeKeyFieldValue) + '''' + 
						' and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
						' and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
						' and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  ''''

		--- Execute the SQL command
		exec (@SQLCmd) 	 	
		--- write the info to the log
		select @MsgText='ERR Updating {[SchemaName]}.DHS_LogDataProcessing table following error  SQLCmd:' + @SQLCmd
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag

	END --- Error copying records
	ELSE BEGIN --- now update the processing log

		--- update the placeholder in processlog with correct values 
		select @SQLCmd='update	{[SchemaName]}.DHS_LogDataProcessing ' + 
						'set	ProcessStatus=' + rtrim(cast(@ErrorCode as varchar(6))) + ','+
								'FileRecords='+ rtrim(cast(@TotalFileRecords as varchar(6))) + ',' +  
								'FileRawRecords=(select count(*) ' +
										'from	'+ rtrim(@oSourceTable) + ' '+
										'where	ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
										'and	ReportOwner=''' + rtrim(@oReportOwner) + '''' +
										'and	ReportType=''' + rtrim(@oReportType) + '''' + 
										'and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
										'and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
										'and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  '''' +
									') ' +
						' where	ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
						' and ReportOwner=''' + rtrim(@oReportOwner) + '''' +
						' and	ReportType=''' + rtrim(@oReportType) + '''' + 
						' and	ReportScope=''' + rtrim(@ReportScopeKeyFieldValue) + '''' + 
						' and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
						' and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
						' and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  ''''

		exec (@SQLCmd) 			
		select @ErrorCode=@@ERROR	
		--- write the info to the log
		select @MsgText='--- Updating {[SchemaName]}.DHS_LogDataProcessing table @ErrorCode=' + cast(@ErrorCode as varchar(15)) + '  SQLCmd:' + @SQLCmd 
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag

	END --- now update the processing log

END --- Copy data from Import RAW to RepType Raw


if @ErrorCode<>0 BEGIN --- an error occurred 

	--- write the info to the log
	select @MsgText='***' + @ErrorFlag + ' SQL='+  @SQLCmd
	select @MsgText=@MsgPrefix + ' ' + @MsgText
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

	select @SQLCmd='update	{[SchemaName]}.DHS_LogDataProcessing ' + 
					'set	ProcessStatus=' + rtrim(cast(@ErrorCode as varchar(6))) + ','+ 
							'FileRecords='+ rtrim(cast(@TotalFileRecords as varchar(6))) + ', ' +   
							'FileRawRecords=' + rtrim(cast(@TotalRepTypeRAWRecords as varchar(6))) + ','  + 
							'Comments=''' + rtrim(@ErrorFlag)   +'''' + 
					' where ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
					' and	ReportOwner=''' + rtrim(@oReportOwner) + '''' +
					' and	ReportType=''' + rtrim(@oReportType) + '''' + 
					' and	ReportScope=''' + rtrim(@ReportScopeKeyFieldValue) + '''' + 
					' and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
					' and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
					' and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  ''''

	--- Execute the SQL command
	exec (@SQLCmd) 	 	

END --- an error occurred 



--- Drop the old RAW headerline working tables
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_HeaderLine' and s.name		=	'{[SchemaName]}')   drop  table {[SchemaName]}.DHS_AData_Raw_DataTemp_HeaderLine
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_DataLines' and s.name		=	'{[SchemaName]}')   drop  table {[SchemaName]}.DHS_AData_Raw_DataTemp_DataLines
--- and the lines the portal staged, once they are in the raw table
if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) = 0 and @ErrorCode = 0 and OBJECT_ID(@oSourceTable + '_Temp') is not null BEGIN
	select @SQLCmd = 'drop table ' + @oSourceTable + '_Temp'
	exec (@SQLCmd)
END

--- now move the processed file to the process queue
