
USE [Sadakat_puan_yonetimi];
GO

BEGIN TRAN;
    EXEC dbo.sp_UyeKaydet @ad = 'Deneme', @soyad = 'Uye', @telefon_no = '05009998877',
                          @eposta = 'deneme@gmail.com', @dogum_tarihi = '2000-12-22';
    SELECT * FROM dbo.vw_UyePuanDurumu WHERE ad = 'Deneme';
ROLLBACK;
GO


BEGIN TRAN;
    EXEC dbo.sp_PuanTransfer @gonderen_id = 5, @alan_id = 4, @puan = 100;
    SELECT * FROM dbo.PuanIslemi WHERE uye_id IN (4, 5) ORDER BY puanislem_id;
ROLLBACK;
GO


BEGIN TRAN;
    EXEC dbo.sp_PuanTransfer @gonderen_id = 4, @alan_id = 5, @puan = 999999;
ROLLBACK;
GO


BEGIN TRAN;
    EXEC dbo.sp_PuanDuzelt @uye_id = 8, @puan = 500, @sebep = 'Deneme duzeltmesi';
    SELECT * FROM dbo.vw_UyePuanDurumu WHERE uye_id = 8;
ROLLBACK;
GO

BEGIN TRAN;
    EXEC dbo.sp_DogumGunuBonus @bonus = 100, @tarih = '2026-05-12';
    SELECT * FROM dbo.PuanIslemi WHERE aciklama LIKE 'Dogum gunu bonusu%';
ROLLBACK;
GO

BEGIN TRAN;
    EXEC dbo.sp_KampanyaEkle @kampanya_adi = 'Yilbasi Denemesi', @baslangic = '2026-12-20',
                             @bitis = '2027-01-05', @bonus_puan = 150,
                             @aciklama = 'Deneme', @kural_idler = '1,10';
    SELECT c.kampanya_id, c.kampanya_adi, kk.kural_id
    FROM dbo.Kampanya c JOIN dbo.Kampanya_Kural kk ON kk.kampanya_id = c.kampanya_id
    WHERE c.kampanya_adi = 'Yilbasi Denemesi';
ROLLBACK;
GO

BEGIN TRAN;
    EXEC dbo.sp_PartnerEkle @partner_adi = 'Deneme Partner', @puan_carpani = 1.30,
                            @telefon = '000', @adres = 'Kayseri', @kategori_idler = '1,3';
    SELECT p.partner_id, p.partner_adi, pk.kategori_id
    FROM dbo.Partner p JOIN dbo.Partner_Kategori pk ON pk.partner_id = p.partner_id
    WHERE p.partner_adi = 'Deneme Partner';
ROLLBACK;
GO

BEGIN TRAN;
    EXEC dbo.sp_SatinAlimEkle @uye_id = 4, @partner_id = 1, @tutar = 1000.00;
    SELECT * FROM dbo.PuanIslemi WHERE uye_id = 4 ORDER BY puanislem_id;
ROLLBACK;
GO

EXEC dbo.sp_UyeEkstre @uye_id = 4;
GO

SELECT @@TRANCOUNT AS acik_transaction;
GO