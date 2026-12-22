
USE [Sadakat_puan_yonetimi];
GO


CREATE OR ALTER FUNCTION dbo.fn_UyeToplamKazanim(@uye_id int)
RETURNS int
AS
BEGIN
    RETURN (SELECT ISNULL(SUM(puan_miktari), 0)
            FROM dbo.PuanIslemi
            WHERE uye_id = @uye_id
              AND ISNULL(islem_tipi, '') <> 'Harcama');
END;
GO


CREATE OR ALTER FUNCTION dbo.fn_UyeBakiye(@uye_id int)
RETURNS int
AS
BEGIN
    RETURN (SELECT ISNULL(SUM(puan_miktari), 0)
            FROM dbo.PuanIslemi
            WHERE uye_id = @uye_id);
END;
GO


CREATE OR ALTER PROCEDURE dbo.sp_SeviyeGuncelle @uye_id int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @toplam int = dbo.fn_UyeToplamKazanim(@uye_id);

    UPDATE dbo.Uye
    SET seviye_id = ISNULL(
            (SELECT TOP 1 seviye_id FROM dbo.Seviye
             WHERE @toplam >= MinPuan AND (MaxPuan IS NULL OR @toplam <= MaxPuan)
             ORDER BY MinPuan DESC),
            (SELECT TOP 1 seviye_id FROM dbo.Seviye ORDER BY MinPuan ASC))
    WHERE uye_id = @uye_id;
END;
GO


CREATE OR ALTER PROCEDURE dbo.sp_SatinAlimEkle
    @uye_id        int,
    @partner_id    int,
    @tutar         decimal(10,2),
    @tarih         date = NULL,
    @bonus_uygula  bit  = 1
AS
BEGIN
    SET NOCOUNT ON;
    IF @tarih IS NULL SET @tarih = CAST(GETDATE() AS date);

    IF @tutar IS NULL OR @tutar <= 0
    BEGIN RAISERROR('Tutar sifirdan buyuk olmali.', 16, 1); RETURN; END

    DECLARE @durum_onay  varchar(50) = 'Onaylan' + NCHAR(305) + 'd' + NCHAR(305);
    DECLARE @tip_kazanim varchar(50) = 'Kazan' + NCHAR(305) + 'm';

    DECLARE @partner_adi    varchar(100),
            @partner_carpan decimal(5,2),
            @kural_carpan   decimal(5,2) = 1.00,
            @bonus          int = 0,
            @puan           int,
            @satinalim_id   int,
            @aciklama       varchar(200);

    IF NOT EXISTS (SELECT 1 FROM dbo.Uye WHERE uye_id = @uye_id AND durum = 1)
    BEGIN RAISERROR('Uye bulunamadi veya pasif.', 16, 1); RETURN; END

    SELECT @partner_adi = partner_adi, @partner_carpan = ISNULL(puan_carpani, 1.00)
    FROM dbo.Partner WHERE partner_id = @partner_id AND aktif_mi = 1;
    IF @@ROWCOUNT = 0
    BEGIN RAISERROR('Partner bulunamadi veya pasif.', 16, 1); RETURN; END


    SELECT TOP 1 @kural_carpan = k.puan_carpani
    FROM dbo.Kural k
    JOIN dbo.Kampanya_Kural kk ON kk.kural_id = k.kural_id
    JOIN dbo.Kampanya c        ON c.kampanya_id = kk.kampanya_id
    WHERE c.aktif_mi = 1
      AND @tarih BETWEEN c.baslangic_tarihi AND c.bitis_tarihi
      AND @tutar >= ISNULL(k.min_alisveris_tutar, 0)
      AND k.puan_carpani IS NOT NULL
    ORDER BY k.puan_carpani DESC;

  
    IF @bonus_uygula = 1
        SELECT @bonus = ISNULL(MAX(bonus_puan), 0)
        FROM dbo.Kampanya
        WHERE aktif_mi = 1 AND @tarih BETWEEN baslangic_tarihi AND bitis_tarihi;

    SET @puan = CAST(FLOOR(@tutar * @partner_carpan * @kural_carpan) AS int) + @bonus;

    
    SET @aciklama = ISNULL(@partner_adi, '') + ' ali' + NCHAR(351) + 'veri' + NCHAR(351) + 'i';

    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO dbo.SatinAlim(uye_id, partner_id, alisveris_tarihi, tutar, islem_durumu)
        VALUES (@uye_id, @partner_id, @tarih, @tutar, @durum_onay);
        SET @satinalim_id = SCOPE_IDENTITY();

        IF @puan <> 0
            INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
            VALUES (@uye_id, @satinalim_id, @tarih, @tip_kazanim, @puan, @aciklama);

        EXEC dbo.sp_SeviyeGuncelle @uye_id;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO


CREATE OR ALTER PROCEDURE dbo.sp_PuanHarca
    @uye_id   int,
    @puan     int,
    @aciklama varchar(200) = 'Puan kullanimi'
AS
BEGIN
    SET NOCOUNT ON;
    IF @puan <= 0
    BEGIN RAISERROR('Puan miktari sifirdan buyuk olmali.', 16, 1); RETURN; END
    IF dbo.fn_UyeBakiye(@uye_id) < @puan
    BEGIN RAISERROR('Yetersiz puan bakiyesi.', 16, 1); RETURN; END

    INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
    VALUES (@uye_id, NULL, CAST(GETDATE() AS date), 'Harcama', -@puan, @aciklama);
END;
GO


CREATE OR ALTER PROCEDURE dbo.sp_SatinAlimIptal @satinalim_id int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @iptal varchar(50) = NCHAR(304) + 'iptal';       
    DECLARE @uye_id int, @puan int;

    SELECT @uye_id = uye_id FROM dbo.SatinAlim
    WHERE satinalim_id = @satinalim_id AND ISNULL(islem_durumu, '') LIKE 'Onaylan%';

    IF @uye_id IS NULL
    BEGIN RAISERROR('Iptal edilecek onayli alisveris bulunamadi.', 16, 1); RETURN; END

    SELECT @puan = ISNULL(SUM(puan_miktari), 0)
    FROM dbo.PuanIslemi
    WHERE satinalim_id = @satinalim_id AND ISNULL(islem_tipi, '') LIKE 'Kazan%';

    BEGIN TRAN;
    UPDATE dbo.SatinAlim SET islem_durumu = @iptal WHERE satinalim_id = @satinalim_id;
    IF @puan > 0
        INSERT INTO dbo.PuanIslemi(uye_id, satinalim_id, islem_tarihi, islem_tipi, puan_miktari, aciklama)
        VALUES (@uye_id, @satinalim_id, CAST(GETDATE() AS date), @iptal, -@puan,
                'Iptal edilen ali' + NCHAR(351) + 'veri' + NCHAR(351));
    EXEC dbo.sp_SeviyeGuncelle @uye_id;
    COMMIT;
END;
GO


CREATE OR ALTER VIEW dbo.vw_UyePuanDurumu AS
SELECT u.uye_id, u.ad, u.soyad, u.durum,
       s.seviye_adi        AS kayitli_seviye,
       h.seviye_adi        AS hesaplanan_seviye,
       t.toplam            AS toplam_kazanilan,
       dbo.fn_UyeBakiye(u.uye_id) AS bakiye
FROM dbo.Uye u
LEFT JOIN dbo.Seviye s ON s.seviye_id = u.seviye_id
CROSS APPLY (SELECT dbo.fn_UyeToplamKazanim(u.uye_id) AS toplam) t
OUTER APPLY (SELECT TOP 1 seviye_adi FROM dbo.Seviye
             WHERE t.toplam >= MinPuan AND (MaxPuan IS NULL OR t.toplam <= MaxPuan)
             ORDER BY MinPuan DESC) h;
GO


CREATE OR ALTER VIEW dbo.vw_PartnerCiro AS
SELECT p.partner_id, p.partner_adi,
       COUNT(sa.satinalim_id)   AS islem_sayisi,
       ISNULL(SUM(sa.tutar), 0) AS toplam_ciro
FROM dbo.Partner p
LEFT JOIN dbo.SatinAlim sa
       ON sa.partner_id = p.partner_id AND ISNULL(sa.islem_durumu, '') LIKE 'Onaylan%'
GROUP BY p.partner_id, p.partner_adi;
GO