/*  AthenaCE - organisation names up to 80 characters.

    1. Organisations.oName (and Transactions_Organisations.oName) become varchar(80).
       oName is part of the primary key (oName, oAddress1, oPostCode), so the key is dropped and recreated
       with the same columns as PK_Organisations.
    2. '/Name' lookups accept a full 80-character name ('/' + 80 = 81 characters):
         ACE.GETOrganisationID  @inFindOrganisation  varchar(50) -> varchar(81)
         ACE.GETKeywordID       @inOrganisationsID   varchar(80) -> varchar(81)
       Nothing else in either function is changed.
    Organisations_Manage (script 15) refuses names longer than 80 characters.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF EXISTS (SELECT 1 FROM ACE.Organisations WHERE LEN(oName) > 80)
    RAISERROR('Some organisation names are longer than 80 characters - shorten them first.', 16, 1);
GO

BEGIN TRAN;
IF (SELECT max_length FROM sys.columns WHERE object_id = OBJECT_ID('ACE.Organisations') AND name = 'oName') <> 80
BEGIN
    DECLARE @pk sysname = (SELECT name FROM sys.key_constraints WHERE parent_object_id = OBJECT_ID('ACE.Organisations') AND type = 'PK');
    DECLARE @sql nvarchar(max) =
          N'ALTER TABLE ACE.Organisations DROP CONSTRAINT ' + QUOTENAME(@pk) + N';'
        + N'ALTER TABLE ACE.Organisations ALTER COLUMN oName varchar(80) NOT NULL;'
        + N'ALTER TABLE ACE.Organisations ADD CONSTRAINT PK_Organisations PRIMARY KEY CLUSTERED (oName, oAddress1, oPostCode);';
    EXEC sp_executesql @sql;
    PRINT 'Organisations.oName is now varchar(80).';
END

IF (SELECT max_length FROM sys.columns WHERE object_id = OBJECT_ID('ACE.Transactions_Organisations') AND name = 'oName') <> 80
BEGIN
    DECLARE @null nvarchar(10) = CASE WHEN (SELECT is_nullable FROM sys.columns WHERE object_id = OBJECT_ID('ACE.Transactions_Organisations') AND name = 'oName') = 1
                                      THEN N' NULL' ELSE N' NOT NULL' END;
    DECLARE @sql2 nvarchar(max) = N'ALTER TABLE ACE.Transactions_Organisations ALTER COLUMN oName varchar(80)' + @null + N';';
    EXEC sp_executesql @sql2;
    PRINT 'Transactions_Organisations.oName is now varchar(80).';
END
COMMIT;
GO

CREATE OR ALTER FUNCTION ACE.GETOrganisationID	(
	@inCMD					varchar(10),  --- GETID / GETNAME
	@inFindOrganisation			varchar(81)   --- OrganisationsID, or '/' + organisation name (up to 80 characters)
)
RETURNS nvarchar(100)
WITH EXECUTE AS CALLER
AS
--[Owner Rtisan Ltd
--[Name			:	ACE_GETOrganisationID
--[Type			:	User Function
--[Purpose		:	Provide ID of given organisation
--[Version 1.1


--[ChangeLog
--[Version			Date		Author			Description
--[1.0				01/01/21	Rab				Initial release version
--[1.1				01/11/26	Rab / Claude	@inFindOrganisation widened to 81 for 80-character names


BEGIN

	declare		@retValue			varchar(100)


	IF 	@inCMD	=	'GETID'	BEGIN --- return ID for name
		if SUBSTRING(@inFindOrganisation,1,1)='/'  BEGIN --- look up using name
			select @retValue	= OrganisationsID
			from ACE.Organisations
			where oName		= 	substring(@inFindOrganisation,2,99)
		END  --- look up using name
		ELSE BEGIN --- look up using ID
			select @retValue	= OrganisationsID
			from ACE.Organisations
			where OrganisationsID		= 	@inFindOrganisation
		END  --- look up using ID
	END --- return ID for name



	IF 	@inCMD	=	'GETNAME'	BEGIN --- return ID for name
		if SUBSTRING(@inFindOrganisation,1,1)='/'  BEGIN --- look up using name
			select @retValue	= oName
			from ACE.Organisations
			where oName		= 	substring(@inFindOrganisation,2,99)
		END  --- look up using name
		ELSE BEGIN --- look up using ID
			select @retValue	= oName
			from ACE.Organisations
			where OrganisationsID		= 	@inFindOrganisation
		END  --- look up using ID
	END --- return ID for name

	RETURN  (@retValue)

END
GO

CREATE OR ALTER FUNCTION ACE.GETKeywordID(	@inCMD					varchar(20),  -- GETID / GETNAME
										@inOrganisationsID		varchar(81),  -- OrganisationsID, or '/' + organisation name (up to 80 characters)
										@inKCategoryName 		varchar(80) null,
										@inKName				varchar(80) null
 )
RETURNS nvarchar(50)
WITH EXECUTE AS CALLER
AS
--[Owner Rtisan Ltd
--[Name			:	ACE_GETKeywordID
--[Type			:	User Function
--[Purpose		:	Provide ID of given keyword
--[Version 1.1


--[ChangeLog
--[Version			Date		Author			Description
--[1.0				01/01/21	Rab				Initial release version
--[1.1				01/11/26	Rab / Claude	@inOrganisationsID widened to 81 for 80-character names

BEGIN

	declare		@retKeywordID			varchar(50),
				@OrganisationsID		varchar(20),
				@OrganisationsID_Value	varchar(100),
				@KName					varchar(100)


	declare		@retValue			varchar(100)

	IF 	@inCMD	=	'GETID'	BEGIN --- return ID for name
		if SUBSTRING(@inOrganisationsID,1,1)='/'  BEGIN --- look up using name

			select	@retValue			= KeywordsID
			from	Keywords
			where	OrganisationsID		=	(select OrganisationsID from Organisations  where oName =  SUBSTRING(@inOrganisationsID,2,99))
			and 	KCategoryName		=	@inKCategoryName
			and		KName				=	@inKName
		END  --- look up using name
		ELSE BEGIN --- look up using ID
			select	@retValue	= KeywordsID
			from	Keywords
			where	OrganisationsID		= 	@inOrganisationsID
			and		KCategoryName		=	@inKCategoryName
			and		KName				=	@Kname
		END  --- look up using ID
	END --- return ID for name


	IF 	@inCMD	=	'GETNAME'	BEGIN --- return ID for name
		select	@retValue			= KName
		from	Keywords
		where	KeywordsID		=	@inOrganisationsID
	END --- return ID for name


	RETURN  (@retValue)
END
GO
