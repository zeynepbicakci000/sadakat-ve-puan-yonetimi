USE [Sadakat_puan_yonetimi];
GO

IF OBJECT_ID('dbo.Odul') IS NULL
CREATE TABLE dbo.Odul(
    odul_id       int IDENTITY(1,1) PRIMARY KEY,
    odul_adi      varchar(100) NOT NULL,
    gerekli_puan  int NOT NULL CHECK (gerekli_puan > 0),
    min_seviye_id int NULL REFERENCES dbo.Seviye(seviye_id), 
    stok          int NOT NULL DEFAULT 0 CHECK (stok >= 0),
    aktif_mi      bit NOT NULL DEFAULT 1
);
GO

IF OBJECT_ID('dbo.OdulKullanim') IS NULL
CREATE TABLE dbo.OdulKullanim(
    kullanim_id   int IDENTITY(1,1) PRIMARY KEY,
    uye_id        int NOT NULL REFERENCES dbo.Uye(uye_id),
    odul_id       int NOT NULL REFERENCES dbo.Odul(odul_id),
    puan          int NOT NULL,
    tarih         datetime NOT NULL DEFAULT GETDATE()
);
GO

CREATE OR ALTER PROCEDURE dbo.sp_OdulAl
    @uye_id  int,
    @odul_id int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @puan int, @min_seviye int, @stok int, @odul_adi varchar(100);
    DECLARE @uye_seviye int, @aktif bit;

    BEGIN TRY
        BEGIN TRAN;

        SELECT @uye_seviye = seviye_id, @aktif = durum
        FROM dbo.Uye WITH (UPDLOCK, HOLDLOCK)
        WHERE uye_id = @uye_id;

        IF ISNULL(@aktif, 0) = 0
            RAISERROR('Uye bulunamadi veya pasif.', 16, 1);

        SELECT @puan = gerekli_puan, @min_seviye = min_seviye_id,
               @stok = stok, @odul_adi = odul_adi
        FROM dbo.Odul WITH (UPDLOCK, HOLDLOCK)
        WHERE odul_id = @odul_id AND aktif_mi = 1;

        IF @puan IS NULL
            RAISERROR('Odul bulunamadi veya pasif.', 16, 1);
        IF @stok <= 0
            RAISERROR('Odul stokta yok.', 16, 1);

        IF @min_seviye IS NOT NULL
           AND ISNULL((SELECT MinPuan FROM dbo.Seviye WHERE seviye_id = @uye_seviye), -1)
             < (SELECT MinPuan FROM dbo.Seviye WHERE seviye_id = @min_seviye)
            RAISERROR('Uye seviyesi bu odul icin yeterli degil.', 16, 1);

        IF dbo.fn_UyeBakiye(@uye_id) < @puan
            RAISERROR('Yetersiz puan bakiyesi.', 16, 1);

        UPDATE dbo.Odul SET stok = stok - 1 WHERE odul_id = @odul_id;

        INSERT INTO dbo.OdulKullanim(uye_id, odul_id, puan)
        VALUES (@uye_id, @odul_id, @puan);

        INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
        VALUES (@uye_id, NULL, CAST(GETDATE() AS date), 'Harcama', -@puan,
                CONCAT('Odul: ', @odul_adi));

        COMMIT;

        SELECT @odul_adi AS alinan_odul, dbo.fn_UyeBakiye(@uye_id) AS kalan_puan;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

