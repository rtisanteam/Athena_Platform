-- Code: Procedure  DHS_DataStoreLoad  v1.1  Data Harvester: refills the data store from the raw table
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER PROCEDURE {[SchemaName]}.DHS_DataStoreLoad
	@inReportOwner			varchar(70)		,
	@inReportType			varchar(70)		,
	@inReportScope			varchar(70)		= null,
	@inCommand				varchar(70)     = null,  --- specify REBUILDSTORE  to delete the data store
	@Debugmode				varchar(5)		='No'
	as
--- DataHub table build
--- Author : R Bassi (27/10/2017)
--- 10/11/2026  Rab / Claude  rows the validation Rejected are not loaded; DataValidation / DataValidationStatus are carried
---                            into the store; dates read with {[SchemaName]}.DHS_SqlDateExpr (dd/mm/yyyy, yyyy-mm-dd, Excel day numbers);
---                            rows loaded logged in {[SchemaName]}.DHS_LogValidation
 
set nocount on
set dateformat dmy

select @Debugmode='Yes'

declare		@SQLCmd				varchar(max),
			@TargetTable		varchar(100),
			@ColumnType			varchar(10),
			@ReportOwner		varchar(70), 
			@SourceTable		varchar(70), 
			@DHRAWColumnName	varchar(100), 
			@iDesiredTitle		varchar(100),
			@iDesiredType		varchar(100),
			@iDesiredLength		varchar(50),
			@DesiredDataType	varchar(MAX),
			@DeDuplicateField	varchar(70),
			@LoadIfNotNULL		varchar(10),
			@LastSourceTable	varchar(100),
			@LastTargetTable	varchar(100),
			@LastReportOwner varchar(100),


			@Insertfields		varchar(max),
			@selectfields		varchar(max),
			@DeDeupFields		varchar(max),
			@NewFieldCheck		varchar(70),
			@MSGPrefix			varchar(70),
			@MsgText			varchar(max),
			@ModuleName			varchar(70),
			@TotalRowCount		int,

			@LoadReportOwner	varchar(70),
			@oReportOwner		varchar(70), 
			@oReportType		varchar(70), 
			@oReportScope		varchar(70), 
			@DataStoreName		varchar(150),
			@SQLCmdline			varchar(max),
			@SQLReturnCode		int			,
			@SQLReturnText		varchar(max)	



select	@LastTargetTable='',@LastSourceTable='',  @LastReportOwner='' , @SQLCmd='', 
		@ModuleName		=rtrim(OBJECT_NAME(@@PROCID))

select @oReportOwner=LTRIM(rtrim(@inReportOwner)), @oReportType=ltrim(rtrim(@inReportType)), @oReportScope=ltrim(rtrim(@inReportScope))

select @DataStoreName='{[SchemaName]}.DHS_AData_Store_' + @oReportOwner + '_' + @oReportType


select	@MSGPrefix		=' ', @Debugmode='YES'


if @Debugmode='Yes' BEGIN --- write processing the info to the log
	select @MsgText=@MSGPrefix + '===> Processing ' + @ModuleName + ' LoadReportOwnerSource=' + @LoadReportOwner 
	exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
END  --- write processing the info to the log



--- get a list of the data fields that needs to be copied across and add a trailer line
DECLARE		CSR_DataFieldsForTable CURSOR  
FOR		select	@DataStoreName as 'TargetTable', ColumnType,  ReportOwner, SourceTable, DHRAWColumnName, 	replace(DesiredTitle,' ','') as 'DesiredTitle',	DesiredType,	DesiredLength,	DeDuplicateField, LoadIfNotNULL 
		from	{[SchemaName]}.DHS_ConfigDataColumnMap
		where	ForDataHub=1
		and		ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
		union
		select	@DataStoreName as 'TargetTable', null, null, 'ZZZENDOFLISTZZZ' as 'SourceTable' , null, 	null, null,	null, null, null
		order by SourceTable, ColumnType desc


		
OPEN CSR_DataFieldsForTable
FETCH NEXT FROM CSR_DataFieldsForTable INTO   @TargetTable,	@ColumnType, @ReportOwner, @SourceTable, @DHRAWColumnName, @iDesiredTitle, @iDesiredType, @iDesiredLength, @DeDuplicateField, @LoadIfNotNULL
WHILE (@@FETCH_STATUS=0) BEGIN  -- read through Columns to be added
	if @Debugmode='Yes' BEGIN --- write processing the info to the log
		select @MsgText=@MSGPrefix + '---- Processing Column : ReportOwner=' + RTRIM(@ReportOwner) + ', Target table=' + rtrim(@TargetTable) +', for field	' + rtrim(@SourceTable) + '.'+ rtrim(@DHRAWColumnName)
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
	END  --- write processing the info to the log

	if @LastSourceTable<>@SourceTable BEGIN  --- Sourcetable change
		--- A new source table  so copy the data over to the datastore
		if @Debugmode='Yes' BEGIN --- write processing the info to the log
			select @MsgText=@MSGPrefix + '-->> Process Table : ' + @LastSourceTable+ ' + so copy data from ' + rtrim(@LastSourceTable) + ' to ' +  rtrim(@LastTargetTable)
			exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END  --- write processing the info to the log

		if @Insertfields<>'' AND (@LoadReportOwner is null OR @LoadReportOwner=@LastReportOwner) BEGIN --- insert data if this table has been selected or by default all 	

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix +  '---> ReportOwner Data loaded : Requested LoadSupplierName= ' + rtrim(@LoadReportOwner) + ',  This ReportOwner=' + rtrim(@LastReportOwner) 
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log


			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '----  Fields to be loaded ' + rtrim(@Insertfields) 
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '----  Delete data from ' + rtrim(@LastTargetTable) + ' for data from ' +  rtrim(@LastSourceTable) 
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log

			--- First delete the data from the store
			select @SQLCmd='delete ' + @LastTargetTable + ' where SourceTable = ''' + @LastSourceTable + ''''
			exec (@SQLCmd)
			select @TotalRowCount=@@ROWCOUNT

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---- Rows Affected :' + cast(@TotalRowCount as varchar(8)) + '---  ' + @SQLCmd
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log

		
			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---- copy Data for table ' + @LastTargetTable
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log
			select @SQLCmd='insert into ' + @LastTargetTable + ' ' + SUBSTRING(@Insertfields,1,LEN(@Insertfields)-1) + ') '
			select  @SQLCmd=@SQLCmd + ' select ''' + rtrim(@LastSourceTable)+ ''' as ' + SUBSTRING(@selectfields,1,len(@selectfields)-1) + ' from ' + @LastSourceTable + ' where isnull(DataValidationStatus, '''') not in (''Rejected'', ''Excluded'')'   -- 20/11/26: Excluded = a user kept the row out
			exec (@SQLCmd)
/*
select '###',@SQLCmd
select @Insertfields
select @selectfields
select @LastSourceTable
*/

			select @TotalRowCount=@@ROWCOUNT
			insert {[SchemaName]}.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RowsCounted)
			values (newid(), getdate(), @oReportOwner, @oReportType, @LastSourceTable, 'Load', 'Loaded', @TotalRowCount)
			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---- Rows Affected :' + cast(@TotalRowCount as varchar(8)) + '---  ' + @SQLCmd
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log


			if @DeDeupFields <>'' BEGIN --- Now process desup if it is needed
				if @ReportOwner='HPE'  select '==>>>****=',@DeDeupFields 	
				
			END --- Now process desup if it is needed


		END --- insert data
		ELSE BEGIN --- ReportOwner not specified no Data loaded

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---* ReportOwner not specified no Data loaded : Requested LoadSupplierName= ' + rtrim(@LoadReportOwner) + ',  This ReportOwner=' + rtrim(@LastReportOwner)
				exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log
		END --- ReportOwner not s01pecified no Data loaded


		if @Debugmode='Yes' BEGIN --- write processing the info to the log
			select @MsgText=@MSGPrefix + '-->> END Process Table : ' + @LastSourceTable+ ' now re-initilise the variables' 
			exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END  --- write processing the info to the log

		--- now re-initilise the variables
		select  @Insertfields='([SourceTable],[ReportOwner],[SourceFileName],[SourceProcessDate],[LoadDate],[DataValidation],[DataValidationStatus],',   -- 1.1: names in brackets 
				@selectfields='SourceTable, ReportOwner, SourceFilename, ProcessDate,getdate() as ''LoadDate'',DataValidation,DataValidationStatus,',
				@DeDeupFields=''
		select @LastSourceTable=rtrim(@SourceTable), @LastTargetTable=Rtrim(@TargetTable), @LastReportOwner=@ReportOwner

	END		--- Sourcetable change

	select @DesiredDataType=
		case	when @iDesiredType='CHAR'					then 'varchar(' + @iDesiredLength + ')'
				when @iDesiredType='varchar'				then 'varchar(' + @iDesiredLength + ')'
				when @iDesiredType='INT'					then 'Int'
				when @iDesiredType='Date'					then 'DateTime'
				when @iDesiredType='Datetime'				then 'DateTime'
				when @iDesiredType in ('REAL','Number') 	then 'real'
				when @iDesiredType='Money'					then 'money'
				else  'varchar(100)'
		END

	if @Debugmode='Yes' BEGIN --- write processing the info to the log
		select @MsgText=@MSGPrefix + '---- Defined Desired Type attributes :' + @DesiredDataType
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
	END  --- write processing the info to the log


	select	@NewFieldCheck=c.name 
	from	sys.objects o  
	join	sys.columns c on o.object_ID=c.Object_ID
	where	o.name = rtrim(SUBSTRING(@DataStoreName,charindex('.',@DataStoreName)+1,999))
	and		c.name = @iDesiredTitle
	
	if 	@NewFieldCheck is null BEGIN --- check if this is a new field 
		--- Add the field to the DataStore
		if @Debugmode='Yes' print '---  Adding new field ' +  @iDesiredTitle + ' '+ @DesiredDataType + ' NULL' 
		select  @SQLCmd='ALTER TABLE ' + @LastTargetTable + ' ADD '+ quotename(@iDesiredTitle) + ' '+ @DesiredDataType + ' NULL'   -- 1.1: a name like Update is a keyword 
		exec (@SQLCmd)
		select @TotalRowCount=@@ROWCOUNT

		if @Debugmode='Yes' BEGIN --- write processing the info to the log
			select @MsgText=@MSGPrefix + '---- Rows Affected :' + cast(@TotalRowCount as varchar(8)) + 'SQLCMD=' +  @SQLCmd
			exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END  --- write processing the info to the log
	END --- check if this is a new field 


 
	--- now build cast command for select command 
	select @DesiredDataType=
			case	when @iDesiredType='CHAR' OR 	@iDesiredType='varchar'	then 'cast(' + @DHRAWColumnName  + ' as ' + 'varchar(' + @iDesiredLength + '))'
					when @iDesiredType='INT'					then 'cast(' + @DHRAWColumnName  + ' as Int )'
					when @iDesiredType in ('Date','Datetime')	then {[SchemaName]}.DHS_SqlDateExpr(@DHRAWColumnName)
					when @iDesiredType in ('REAL','Number','Money') 	then 'case
																		when Try_Cast(replace(trim( '+ @DHRAWColumnName	+ ' ),'' '','''') as real) is not null then cast(replace(rtrim(ltrim(  '+ @DHRAWColumnName	+ '  )),'' '','''' ) as real)
																		when Try_Cast(replace(trim( '+ @DHRAWColumnName	+ ' ),'','','''') as real) is not null then cast(replace(rtrim(ltrim(  '+ @DHRAWColumnName	+ '  )),'','','''' ) as real)
																		when Try_Cast(replace(rtrim(ltrim( '+ @DHRAWColumnName	+ ' )),''-'','''') as real) is not null then cast(replace(rtrim(ltrim(  '+ @DHRAWColumnName	+ '  )),''-'','''' ) as real)
																		when '+ @DHRAWColumnName	+ ' is null then cast(0 as real)
																		when TRY_CAST( '+ @DHRAWColumnName	+ ' as real ) is not null then cast('+ @DHRAWColumnName	+ ' as real)
																		else NULL
																	end' 
					when @iDesiredType='Money'					then 'case when TRY_PARSE('+ @DHRAWColumnName+' as money)		is not null  then  cast(' + @DHRAWColumnName  + ' as money ) ELSE null END'
					else  'cast(' + @DHRAWColumnName  + ' as ' + 'varchar(max))'
					
			END
--- select '###in>',@TargetTable,	@ColumnType, @ReportOwner, @SourceTable, @DHRAWColumnName, @iDesiredTitle, @iDesiredType, @iDesiredLength, @DeDuplicateField, @LoadIfNotNULL
--- select '###fields>',charindex(@iDesiredTitle, @Insertfields),@iDesiredTitle,@Insertfields
	--- check if this field is already in the list of fields
---  tester when a filed ended with the same name select concat('',@iDesiredTitle,','), @Insertfields, charindex(concat('',@iDesiredTitle,','), @Insertfields)
	-- 1.1 (28/11/26): each name in brackets, so Owner is not found inside ReportOwner (Owner was never loaded) and Update is not a keyword
	if charindex(concat('[',@iDesiredTitle,'],'), @Insertfields)=0 BEGIN  -- new field to be added to the insert list

		select	@Insertfields	=@Insertfields + '['+@iDesiredTitle+']' + ',' ,
				@selectfields	=@selectfields + @DesiredDataType + ','

		select @MsgText=@MSGPrefix + '---- Adding to INSERT field list :' + @Insertfields
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText

		select @MsgText=@MSGPrefix + '---- Adding to SELECT field list :' + @selectfields
		exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText


		if @DeDuplicateField ='Yes' BEGIN  -- Check is this is dedup field
			select @DeDeupFields	=@DeDeupFields + @DHRAWColumnName + ','

			select @MsgText=@MSGPrefix + '---- Adding to DEDUP field list :' + @DeDeupFields
			exec {[SchemaName]}.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText

		END -- Check is this is dedup field


	end -- new field to be added to the insert list

	
	FETCH NEXT FROM CSR_DataFieldsForTable INTO  @TargetTable,	@ColumnType, @ReportOwner, @SourceTable, @DHRAWColumnName, @iDesiredTitle, @iDesiredType, @iDesiredLength, @DeDuplicateField, @LoadIfNotNULL
END -- read through Columns to be added

CLOSE		CSR_DataFieldsForTable
DEALLOCATE	CSR_DataFieldsForTable
