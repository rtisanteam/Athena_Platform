/*  43_ACE_organisation_policy_defaults.sql  (release 6.11.9.002 - restore the sign-in policy defaults on Organisations)

    Script 17 gave Organisations.oPasswordExpiryDays, oTwoFactorDays and oForce2FA their defaults (90, 30, 0), but on the
    live database the three default constraints had gone, so adding an organisation (Organisations_Manage ADD,
    Organisations_Edit ADDCHILD, Directory_Register) failed with "Cannot insert the value NULL into column
    'oPasswordExpiryDays'". This puts them back. Safe to run again.
*/
SET NOCOUNT ON;
GO

IF OBJECT_ID('ACE.DF_Organisations_PwdDays') IS NULL
    ALTER TABLE ACE.Organisations ADD CONSTRAINT DF_Organisations_PwdDays  DEFAULT 90 FOR oPasswordExpiryDays;
IF OBJECT_ID('ACE.DF_Organisations_2FADays') IS NULL
    ALTER TABLE ACE.Organisations ADD CONSTRAINT DF_Organisations_2FADays  DEFAULT 30 FOR oTwoFactorDays;
IF OBJECT_ID('ACE.DF_Organisations_Force2FA') IS NULL
    ALTER TABLE ACE.Organisations ADD CONSTRAINT DF_Organisations_Force2FA DEFAULT 0  FOR oForce2FA;
GO

SELECT Col = COL_NAME(parent_object_id, parent_column_id), DefaultName = name, Value = definition
FROM   sys.default_constraints WHERE parent_object_id = OBJECT_ID('ACE.Organisations') ORDER BY 1;
GO
