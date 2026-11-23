-- Code: Function  Store_OwnerID  v1.0  The organisation that runs the Store (the System setting Library / Owner holds its company code)
CREATE OR ALTER FUNCTION {[SchemaName]}.Store_OwnerID ()
RETURNS nvarchar(20)
AS
--[Purpose : the organisation that runs the Store (CFGC: Cash for Growth Club Client Manager, code CFGCLUB). Found by its
--[          company code, so renaming the organisation changes nothing.
--[1.0              23/11/26    Rab / Claude    Initial release
BEGIN
    DECLARE @Code varchar(80) = (SELECT TOP 1 kDescription FROM {[SchemaName]}.Keywords
                                 WHERE OrganisationsID = {[SchemaName]}.GETOrganisationID('GETID', '/System') AND kCategoryName = 'Library' AND kName = 'Owner');
    RETURN {[SchemaName]}.GETOrganisationID('GETID', @Code);
END
