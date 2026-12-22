
USE [Sadakat_puan_yonetimi];
GO


IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.Seviye') AND name = 'MaxPuan' AND is_nullable = 0)
    ALTER TABLE dbo.Seviye ALTER COLUMN MaxPuan int NULL;

IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.SatinAlim') AND name = 'tutar' AND precision < 10)
    ALTER TABLE dbo.SatinAlim ALTER COLUMN tutar decimal(10,2) NULL;

IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.Kural') AND name = 'min_alisveris_tutar' AND precision < 10)
BEGIN
    DECLARE @dfk sysname;
    SELECT @dfk = dc.name
    FROM sys.default_constraints dc
    JOIN sys.columns c ON c.object_id = dc.parent_object_id AND c.column_id = dc.parent_column_id
    WHERE dc.parent_object_id = OBJECT_ID('dbo.Kural') AND c.name = 'min_alisveris_tutar';

    IF @dfk IS NOT NULL EXEC('ALTER TABLE dbo.Kural DROP CONSTRAINT ' + @dfk);
    UPDATE dbo.Kural SET min_alisveris_tutar = 0 WHERE min_alisveris_tutar IS NULL;
    ALTER TABLE dbo.Kural ALTER COLUMN min_alisveris_tutar decimal(10,2) NOT NULL;
    ALTER TABLE dbo.Kural ADD DEFAULT ((0)) FOR min_alisveris_tutar;
END
GO


IF OBJECT_ID('CK_Puan_Tip') IS NOT NULL
    ALTER TABLE dbo.PuanIslemi DROP CONSTRAINT CK_Puan_Tip;
IF OBJECT_ID('CK_Puan_Miktar') IS NOT NULL
    ALTER TABLE dbo.PuanIslemi DROP CONSTRAINT CK_Puan_Miktar;
ALTER TABLE dbo.PuanIslemi ADD CONSTRAINT CK_Puan_Miktar CHECK (puan_miktari <> 0);

IF OBJECT_ID('CK_Seviye_Aralik') IS NULL
    ALTER TABLE dbo.Seviye     ADD CONSTRAINT CK_Seviye_Aralik   CHECK (MaxPuan IS NULL OR MinPuan <= MaxPuan);
IF OBJECT_ID('CK_Partner_Carpan') IS NULL
    ALTER TABLE dbo.Partner    ADD CONSTRAINT CK_Partner_Carpan  CHECK (puan_carpani > 0);
IF OBJECT_ID('CK_Kural_Carpan') IS NULL
    ALTER TABLE dbo.Kural      ADD CONSTRAINT CK_Kural_Carpan    CHECK (puan_carpani > 0);
IF OBJECT_ID('CK_Kampanya_Tarih') IS NULL
    ALTER TABLE dbo.Kampanya   ADD CONSTRAINT CK_Kampanya_Tarih  CHECK (bitis_tarihi >= baslangic_tarihi);
IF OBJECT_ID('CK_SatinAlim_Tutar') IS NULL
    ALTER TABLE dbo.SatinAlim  ADD CONSTRAINT CK_SatinAlim_Tutar CHECK (tutar > 0);
IF OBJECT_ID('DF_SatinAlim_Tarih') IS NULL
    ALTER TABLE dbo.SatinAlim  ADD CONSTRAINT DF_SatinAlim_Tarih DEFAULT (CAST(GETDATE() AS date)) FOR alisveris_tarihi;
IF OBJECT_ID('DF_Uye_Kayit') IS NULL
    ALTER TABLE dbo.Uye        ADD CONSTRAINT DF_Uye_Kayit       DEFAULT (CAST(GETDATE() AS date)) FOR kayit_tarihi;
IF OBJECT_ID('DF_Puan_Tarih') IS NULL
    ALTER TABLE dbo.PuanIslemi ADD CONSTRAINT DF_Puan_Tarih      DEFAULT (CAST(GETDATE() AS date)) FOR islem_tarihi;
GO


IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_SatinAlim_Uye')
    CREATE INDEX IX_SatinAlim_Uye  ON dbo.SatinAlim(uye_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_SatinAlim_Part')
    CREATE INDEX IX_SatinAlim_Part ON dbo.SatinAlim(partner_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_PuanIslemi_Uye')
    CREATE INDEX IX_PuanIslemi_Uye ON dbo.PuanIslemi(uye_id);
GO


SELECT name AS kisit_adi FROM sys.objects
WHERE name LIKE 'CK[_]%' OR name LIKE 'DF[_]%'
ORDER BY name;
GO