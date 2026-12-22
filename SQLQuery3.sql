
USE [Sadakat_puan_yonetimi];
GO

CREATE OR ALTER PROCEDURE dbo.sp_UyeKaydet
    @ad             varchar(50),
    @soyad          varchar(50),
    @telefon_no     varchar(50),
    @eposta         varchar(50),
    @dogum_tarihi   date = NULL,
    @hosgeldin_puan int  = 100
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF EXISTS (SELECT 1 FROM dbo.Uye WHERE telefon_no = @telefon_no OR eposta = @eposta)
    BEGIN RAISERROR('Bu telefon veya e-posta ile kayitli bir uye var.', 16, 1); RETURN; END

    DECLARE @tip_kazanim varchar(50)  = 'Kazan' + NCHAR(305) + 'm';
    DECLARE @aciklama    varchar(200) = 'Ho' + NCHAR(351) + ' geldin puan' + NCHAR(305);
    DECLARE @bugun       date = CAST(GETDATE() AS date);
    DECLARE @seviye_id   int  = (SELECT TOP 1 seviye_id FROM dbo.Seviye ORDER BY MinPuan ASC);
    DECLARE @uye_id      int;

    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO dbo.Uye(ad, soyad, telefon_no, eposta, dogum_tarihi, kayit_tarihi, seviye_id, durum)
        VALUES (@ad, @soyad, @telefon_no, @eposta, @dogum_tarihi, @bugun, @seviye_id, 1);
        SET @uye_id = SCOPE_IDENTITY();

        IF @hosgeldin_puan > 0
            INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
            VALUES (@uye_id, NULL, @bugun, @tip_kazanim, @hosgeldin_puan, @aciklama);

        EXEC dbo.sp_SeviyeGuncelle @uye_id;
        COMMIT;

        SELECT @uye_id AS yeni_uye_id;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_PuanTransfer
    @gonderen_id int,
    @alan_id     int,
    @puan        int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @puan IS NULL OR @puan <= 0
    BEGIN RAISERROR('Puan miktari sifirdan buyuk olmali.', 16, 1); RETURN; END
    IF @gonderen_id = @alan_id
    BEGIN RAISERROR('Gonderen ve alan uye ayni olamaz.', 16, 1); RETURN; END
    IF (SELECT COUNT(*) FROM dbo.Uye WHERE uye_id IN (@gonderen_id, @alan_id) AND durum = 1) <> 2
    BEGIN RAISERROR('Uyelerden biri bulunamadi veya pasif.', 16, 1); RETURN; END

    DECLARE @tip_kazanim varchar(50) = 'Kazan' + NCHAR(305) + 'm';
    DECLARE @bugun date = CAST(GETDATE() AS date);
    DECLARE @kilit int;

    BEGIN TRY
        BEGIN TRAN;

        SELECT @kilit = uye_id FROM dbo.Uye WITH (UPDLOCK, HOLDLOCK) WHERE uye_id = @gonderen_id;

        IF dbo.fn_UyeBakiye(@gonderen_id) < @puan
            RAISERROR('Yetersiz puan bakiyesi.', 16, 1);

        INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
        VALUES (@gonderen_id, NULL, @bugun, 'Harcama', -@puan,
                CONCAT('Puan transferi - alan uye ', @alan_id));

        INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
        VALUES (@alan_id, NULL, @bugun, @tip_kazanim, @puan,
                CONCAT('Puan transferi - gonderen uye ', @gonderen_id));

        EXEC dbo.sp_SeviyeGuncelle @alan_id;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_PuanDuzelt
    @uye_id int,
    @puan   int,
    @sebep  varchar(200)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @puan IS NULL OR @puan = 0
    BEGIN RAISERROR('Puan miktari sifir olamaz.', 16, 1); RETURN; END
    IF @sebep IS NULL OR LTRIM(RTRIM(@sebep)) = ''
    BEGIN RAISERROR('Duzeltme sebebi yazilmali.', 16, 1); RETURN; END
    IF NOT EXISTS (SELECT 1 FROM dbo.Uye WHERE uye_id = @uye_id)
    BEGIN RAISERROR('Uye bulunamadi.', 16, 1); RETURN; END

    BEGIN TRY
        BEGIN TRAN;

        IF @puan < 0 AND dbo.fn_UyeBakiye(@uye_id) + @puan < 0
            RAISERROR('Duzeltme bakiyeyi eksiye dusurur.', 16, 1);

        INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
        VALUES (@uye_id, NULL, CAST(GETDATE() AS date), 'Duzeltme', @puan, @sebep);

        EXEC dbo.sp_SeviyeGuncelle @uye_id;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_DogumGunuBonus
    @bonus int  = 100,
    @tarih date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @tarih IS NULL SET @tarih = CAST(GETDATE() AS date);
    IF @bonus <= 0
    BEGIN RAISERROR('Bonus sifirdan buyuk olmali.', 16, 1); RETURN; END

    DECLARE @tip_kazanim varchar(50)  = 'Kazan' + NCHAR(305) + 'm';
    DECLARE @aciklama    varchar(200) = 'Dogum gunu bonusu ' + CAST(YEAR(@tarih) AS varchar(4));
    DECLARE @id int, @adet int = 0;

    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
        SELECT u.uye_id, NULL, @tarih, @tip_kazanim, @bonus, @aciklama
        FROM dbo.Uye u
        WHERE u.durum = 1
          AND u.dogum_tarihi IS NOT NULL
          AND MONTH(u.dogum_tarihi) = MONTH(@tarih)
          AND DAY(u.dogum_tarihi)   = DAY(@tarih)
          AND NOT EXISTS (SELECT 1 FROM dbo.PuanIslemi p
                          WHERE p.uye_id = u.uye_id AND p.aciklama = @aciklama);
        SET @adet = @@ROWCOUNT;

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT uye_id FROM dbo.PuanIslemi
            WHERE aciklama = @aciklama AND islem_tarihi = @tarih;
        OPEN cur;
        FETCH NEXT FROM cur INTO @id;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.sp_SeviyeGuncelle @id;
            FETCH NEXT FROM cur INTO @id;
        END
        CLOSE cur;
        DEALLOCATE cur;

        COMMIT;
        SELECT @adet AS bonus_verilen_uye_sayisi;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_KampanyaEkle
    @kampanya_adi varchar(100),
    @baslangic    date,
    @bitis        date,
    @bonus_puan   int = 0,
    @aciklama     varchar(250) = NULL,
    @kural_idler  varchar(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @bitis < @baslangic
    BEGIN RAISERROR('Bitis tarihi baslangictan once olamaz.', 16, 1); RETURN; END

    IF @kural_idler IS NOT NULL AND EXISTS (
        SELECT 1 FROM STRING_SPLIT(@kural_idler, ',') s
        WHERE LTRIM(RTRIM(s.value)) <> ''
          AND (TRY_CAST(LTRIM(RTRIM(s.value)) AS int) IS NULL
               OR NOT EXISTS (SELECT 1 FROM dbo.Kural k
                              WHERE k.kural_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS int))))
    BEGIN RAISERROR('Kural listesinde gecersiz kural_id var.', 16, 1); RETURN; END

    DECLARE @kampanya_id int;

    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO dbo.Kampanya(kampanya_adi, baslangic_tarihi, bitis_tarihi, bonus_puan, aktif_mi, aciklama)
        VALUES (@kampanya_adi, @baslangic, @bitis, @bonus_puan, 1, @aciklama);
        SET @kampanya_id = SCOPE_IDENTITY();

        IF @kural_idler IS NOT NULL
            INSERT INTO dbo.Kampanya_Kural(kampanya_id, kural_id)
            SELECT DISTINCT @kampanya_id, TRY_CAST(LTRIM(RTRIM(s.value)) AS int)
            FROM STRING_SPLIT(@kural_idler, ',') s
            WHERE LTRIM(RTRIM(s.value)) <> '';

        COMMIT;
        SELECT @kampanya_id AS yeni_kampanya_id;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_PartnerEkle
    @partner_adi    varchar(100),
    @puan_carpani   decimal(5,2) = 1.00,
    @telefon        varchar(50)  = NULL,
    @adres          varchar(200) = NULL,
    @kategori_idler varchar(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @puan_carpani IS NULL OR @puan_carpani <= 0
    BEGIN RAISERROR('Puan carpani sifirdan buyuk olmali.', 16, 1); RETURN; END

    IF @kategori_idler IS NOT NULL AND EXISTS (
        SELECT 1 FROM STRING_SPLIT(@kategori_idler, ',') s
        WHERE LTRIM(RTRIM(s.value)) <> ''
          AND (TRY_CAST(LTRIM(RTRIM(s.value)) AS int) IS NULL
               OR NOT EXISTS (SELECT 1 FROM dbo.Kategori k
                              WHERE k.kategori_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS int))))
    BEGIN RAISERROR('Kategori listesinde gecersiz kategori_id var.', 16, 1); RETURN; END

    DECLARE @partner_id int;

    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO dbo.Partner(partner_adi, puan_carpani, telefon, adres, aktif_mi)
        VALUES (@partner_adi, @puan_carpani, @telefon, @adres, 1);
        SET @partner_id = SCOPE_IDENTITY();

        IF @kategori_idler IS NOT NULL
            INSERT INTO dbo.Partner_Kategori(partner_id, kategori_id)
            SELECT DISTINCT @partner_id, TRY_CAST(LTRIM(RTRIM(s.value)) AS int)
            FROM STRING_SPLIT(@kategori_idler, ',') s
            WHERE LTRIM(RTRIM(s.value)) <> '';

        COMMIT;
        SELECT @partner_id AS yeni_partner_id;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_UyeDurumDegistir
    @uye_id int,
    @durum  bit
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;
        UPDATE dbo.Uye SET durum = @durum WHERE uye_id = @uye_id;
        IF @@ROWCOUNT = 0
            RAISERROR('Uye bulunamadi.', 16, 1);
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_UyeEkstre @uye_id int
AS
BEGIN
    SET NOCOUNT ON;
    SELECT puanislem_id, islem_tarihi, islem_tipi, puan_miktari, aciklama,
           SUM(puan_miktari) OVER (ORDER BY islem_tarihi, puanislem_id
                                   ROWS UNBOUNDED PRECEDING) AS yurutulen_bakiye
    FROM dbo.PuanIslemi
    WHERE uye_id = @uye_id
    ORDER BY islem_tarihi, puanislem_id;
END;
GO