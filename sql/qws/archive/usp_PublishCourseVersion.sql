-- Archived 24 Nov 2026 from QWS (created 18 Nov 2026, not in the repo; its tables never existed)

CREATE   PROCEDURE [QWS].[usp_PublishCourseVersion]
    @CourseVersionID bigint
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRAN;
    DECLARE @CourseID bigint;
    SELECT @CourseID=CourseID FROM [QWS].[CourseVersions] WHERE CourseVersionID=@CourseVersionID AND StatusCode='Draft';
    IF @CourseID IS NULL THROW 51102, 'Draft course version not found.', 1;
    UPDATE [QWS].[CourseVersions] SET StatusCode='Published', PublishedAt=SYSUTCDATETIME() WHERE CourseVersionID=@CourseVersionID;
    UPDATE [QWS].[CourseVersions] SET StatusCode='Superseded' WHERE CourseID=@CourseID AND CourseVersionID<>@CourseVersionID AND StatusCode='Published';
    UPDATE [QWS].[Courses] SET CurrentVersionID=@CourseVersionID WHERE CourseID=@CourseID;
    COMMIT;
END;
