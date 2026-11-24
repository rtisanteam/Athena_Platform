-- Archived 24 Nov 2026 from QWS (created 18 Nov 2026, not in the repo; its tables never existed)

/*=============================================================================
  09. STORED PROCEDURES
=============================================================================*/
CREATE   PROCEDURE [QWS].[usp_PublishFormVersion]
    @FormVersionID bigint
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRAN;
    DECLARE @FormID bigint;
    SELECT @FormID=FormID FROM [QWS].[FormVersions] WHERE FormVersionID=@FormVersionID AND StatusCode='Draft';
    IF @FormID IS NULL THROW 51101, 'Draft form version not found.', 1;
    UPDATE [QWS].[FormVersions]
       SET StatusCode='Published', PublishedAt=SYSUTCDATETIME()
     WHERE FormVersionID=@FormVersionID;
    UPDATE [QWS].[FormVersions]
       SET StatusCode='Superseded'
     WHERE FormID=@FormID AND FormVersionID<>@FormVersionID AND StatusCode='Published';
    UPDATE [QWS].[Forms] SET CurrentVersionID=@FormVersionID WHERE FormID=@FormID;
    COMMIT;
END;
