/*  32_CFG_column_map_confirm.sql  (27 Nov 2026: the column map, each column's store field confirmed by a person)

    1. DHS_ConfigDataColumnMap gets MapConfirmed / MapConfirmedBy: when, and by whom, a loaded column's store field was
       confirmed on tab 3 (Column map and load): the workbook field it was matched to, or a new field added to the store
       under the name given. The portal loads only when every loaded column is confirmed. A column new to the map (from a
       file with a new heading) starts unconfirmed; changing where a column goes clears its confirmation.
    2. Store field names in one style, letters and digits with each word capitalised (BusinessType, not Business_Type),
       for the data sets whose store has not been built yet (renaming a built store's columns is a column map change made
       on tab 3, which rebuilds the store). Only names with an _ are changed; a name another column has already is left.
    Safe to run again.
*/
SET NOCOUNT ON;
GO
IF COL_LENGTH('CFG.DHS_ConfigDataColumnMap', 'MapConfirmed') IS NULL
    ALTER TABLE CFG.DHS_ConfigDataColumnMap ADD MapConfirmed datetime NULL;
IF COL_LENGTH('CFG.DHS_ConfigDataColumnMap', 'MapConfirmedBy') IS NULL
    ALTER TABLE CFG.DHS_ConfigDataColumnMap ADD MapConfirmedBy varchar(60) NULL;
GO
---------------------------------------------------------------------------------------------- 2. BusinessType, not Business_Type
;WITH n AS (
    SELECT m.ID, m.ReportOwner, m.ReportType, m.DesiredTitle,
           NewTitle = (SELECT STRING_AGG(CASE WHEN p.value COLLATE Latin1_General_CS_AS = UPPER(p.value)
                                              THEN UPPER(LEFT(p.value, 1)) + LOWER(SUBSTRING(p.value, 2, 100))
                                              ELSE UPPER(LEFT(p.value, 1)) + SUBSTRING(p.value, 2, 100) END, '')
                              WITHIN GROUP (ORDER BY CAST(p.[key] AS int))
                       FROM OPENJSON(CONCAT('["', REPLACE(m.DesiredTitle, '_', '","'), '"]')) p WHERE p.value <> '')
    FROM   CFG.DHS_ConfigDataColumnMap m
    WHERE  m.ColumnType = 'Report' AND m.DesiredTitle LIKE '%[_]%' AND m.DesiredTitle NOT LIKE '%[^A-Za-z0-9_]%'
    AND    OBJECT_ID(CONCAT('CFG.DHS_AData_Store_', m.ReportOwner, '_', m.ReportType)) IS NULL
)
UPDATE m SET DesiredTitle = n.NewTitle
OUTPUT n.ReportType, deleted.DesiredTitle AS WasTitle, inserted.DesiredTitle AS NowTitle
FROM   CFG.DHS_ConfigDataColumnMap m
JOIN   n ON n.ID = m.ID
WHERE  n.NewTitle LIKE '[A-Za-z]%'
AND    NOT EXISTS (SELECT 1 FROM n x WHERE x.ReportOwner = n.ReportOwner AND x.ReportType = n.ReportType AND x.ID <> n.ID AND x.NewTitle = n.NewTitle)
AND    NOT EXISTS (SELECT 1 FROM CFG.DHS_ConfigDataColumnMap x WHERE x.ReportOwner = n.ReportOwner AND x.ReportType = n.ReportType AND x.ID <> n.ID AND x.DesiredTitle = n.NewTitle);
