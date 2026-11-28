"""Prove "da utente" del salvataggio e delle password di P7M Viewer PA 2.4.2.

I campioni in samples/scenari_openssl sono firmati con openssl (cms -sign).
"""
import os
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
import unittest
from unittest.mock import patch

from PySide6.QtWidgets import QApplication

from p7m_decoder import P7MDecoder
from p7m_viewer import P7MViewerWindow
from services.pdf_security import pdf_encryption_state, pdf_requires_password
import scenari_utente as su

FIX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "samples", "scenari_openssl")


def read(name):
    with open(os.path.join(FIX, name), "rb") as handle:
        return handle.read()


def go(name, plain=None, password=None):
    return su.run(os.path.join(FIX, name), read(plain) if plain else None, password)


def kinds(result):
    return [su.classify(label) for label in result["scelte"]]


class SalvataggioWindowsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QApplication.instance() or QApplication([])

    def test_motore_pdf_distingue_password_restrizioni_e_testo(self):
        self.assertEqual(pdf_encryption_state(read("semplice.pdf")), "none")
        self.assertEqual(pdf_encryption_state(read("parola_encrypt.pdf")), "none")
        for name in ("restr_aes256.pdf", "restr_aes128.pdf", "restr_rc4.pdf"):
            self.assertEqual(pdf_encryption_state(read(name)), "restrictions", name)
            self.assertFalse(pdf_requires_password(read(name)), name)
        for name in ("password_aes256.pdf", "password_rc4.pdf"):
            self.assertTrue(pdf_requires_password(read(name)), name)
        self.assertEqual(pdf_encryption_state(b"non e un pdf"), "unknown")

    def test_pdf_normale_nessuna_copia_senza_password_e_originale_per_primo(self):
        r = go("semplice.pdf.p7m", "semplice.pdf")
        self.assertEqual(kinds(r), ["originale", "estratto"])
        self.assertEqual(r["prompts"], 0)
        for info in r["salvati"].values():
            self.assertTrue(info["ok"])

    def test_pdf_con_sole_restrizioni_non_offre_senza_password(self):
        for name in ("restr_aes256", "restr_aes128", "restr_rc4"):
            for sample in (name + ".pdf.p7m", name + ".pdf"):
                r = go(sample, name + ".pdf")
                self.assertEqual(r["prompts"], 0, sample)
                self.assertNotIn("senza_password", kinds(r), sample)
                first = list(r["salvati"])[0]
                self.assertEqual(su.classify(first), "originale", sample)
                self.assertEqual(r["pagine"], 1, sample)

    def test_pdf_con_password_vera_offre_senza_password_solo_dopo_sblocco(self):
        for name in ("password_aes256", "password_rc4"):
            r = go(name + ".pdf.p7m", name + ".pdf", su.PASSWORD)
            self.assertEqual(r["prompts"], 1)
            self.assertEqual(kinds(r), ["originale", "estratto", "senza_password"])
            self.assertTrue(all(i["ok"] for i in r["salvati"].values()))
        r = go("password_aes256.pdf", "password_aes256.pdf", su.PASSWORD)
        self.assertIn("senza_password", kinds(r))

    def test_password_errata_poi_annulla_non_offre_senza_password_ma_salva_originale(self):
        r = go("password_aes256.pdf.p7m", "password_aes256.pdf", "sbagliata")
        self.assertEqual(r["prompts"], 2)
        self.assertEqual(kinds(r), ["originale", "estratto"])
        self.assertTrue(all(i["ok"] for i in r["salvati"].values()))

    def test_parola_encrypt_nel_testo_non_e_pdf_protetto(self):
        for sample in ("parola_encrypt.pdf", "parola_encrypt.pdf.p7m"):
            r = go(sample, "parola_encrypt.pdf")
            self.assertEqual(r["prompts"], 0)
            self.assertNotIn("senza_password", kinds(r))
        res = P7MDecoder.decode_file(os.path.join(FIX, "parola_encrypt.pdf"))
        self.assertNotIn("protetto", res["signer_info"]["signer_name"])
        res = P7MDecoder.decode_file(os.path.join(FIX, "restr_aes256.pdf"))
        self.assertIn("restrizioni", res["signer_info"]["signer_name"])
        res = P7MDecoder.decode_file(os.path.join(FIX, "password_aes256.pdf"))
        self.assertIn("protetto", res["signer_info"]["signer_name"])

    def test_originale_salvato_identico_per_ogni_formato(self):
        samples = {
            "base64_pec.pdf.p7m": "semplice.pdf", "pem_gmail.pdf.p7m": "semplice.pdf",
            "doppia.pdf.p7m.p7m": "semplice.pdf", "IT01234567890_00001.xml.p7m": "fattura.xml",
            "foto.jpg.p7m": "foto.jpg", "lettera.docx.p7m": "lettera.docx",
            "relazione.finale.v2.pdf.p7m": "semplice.pdf", "CONTRATTO FINALE.PDF.P7M": "semplice.pdf",
            "Verbale n°3 – Comune di Città (copia).pdf.p7m": "semplice.pdf",
        }
        for sample, plain in samples.items():
            r = go(sample, plain)
            self.assertIsNone(r["errore"], sample)
            self.assertEqual(kinds(r)[0], "originale", sample)
            self.assertEqual(len(r["salvati"]), 2, sample)
            for label, info in r["salvati"].items():
                self.assertTrue(info["ok"], (sample, label))

    def test_nomi_e_estensioni(self):
        r = go("senza_estensione", "semplice.pdf")
        names = [i["nome"] for i in r["salvati"].values()]
        self.assertEqual(names, ["senza_estensione.p7m", "senza_estensione.pdf"])
        r = go("nome_senza_ext_interna.p7m", "semplice.pdf")
        self.assertEqual([i["nome"] for i in r["salvati"].values()],
                         ["nome_senza_ext_interna.p7m", "nome_senza_ext_interna.pdf"])
        r = go("doppia.pdf.p7m.p7m", "semplice.pdf")
        self.assertEqual([i["nome"] for i in r["salvati"].values()], ["doppia.pdf.p7m.p7m", "doppia.pdf"])
        # file aperto direttamente: niente piu "estratto.pdf"
        r = go("semplice.pdf", "semplice.pdf")
        self.assertEqual([i["nome"] for i in r["salvati"].values()], ["semplice.pdf"])
        r = go("fattura.xml", "fattura.xml")
        self.assertEqual([i["nome"] for i in r["salvati"].values()], ["fattura.xml"])

    def test_base64_senza_intestazioni_si_apre(self):
        res = P7MDecoder.decode_file(os.path.join(FIX, "base64_pec.pdf.p7m"))
        self.assertTrue(res["success"])
        self.assertEqual(res["payload"], read("semplice.pdf"))
        self.assertEqual(res["original_bytes"], read("base64_pec.pdf.p7m"))

    def test_file_vuoto_o_finto_hanno_messaggio_chiaro(self):
        r = go("vuoto.p7m")
        self.assertIn("vuoto", r["errore"])
        self.assertNotIn("ASN.1", r["errore"].split("Dettaglio tecnico")[0])
        r = go("finto.p7m")
        self.assertIn("non è un file firmato", r["errore"])
        self.assertIn("finto.p7m", r["errore"])

    def test_firma_alterata_resta_visibile_e_originale_salvabile(self):
        for sample in ("manomesso.pdf.p7m", "corrotto_bytes.pdf.p7m"):
            r = go(sample)
            self.assertIn("NON VALIDA", r["badge"], sample)
            self.assertEqual(kinds(r)[0], "originale")
            self.assertTrue(list(r["salvati"].values())[0]["ok"])

    def test_errori_di_salvataggio_in_italiano(self):
        with patch.object(P7MViewerWindow, "check_for_updates"):
            window = P7MViewerWindow()
        try:
            window._latest_load = os.path.join(FIX, "semplice.pdf.p7m")
            window._display_file(window._latest_load, P7MDecoder.decode_file(window._latest_load))
            messages = []
            for error in (PermissionError(13, "denied"), OSError(28, "No space left on device"),
                          FileNotFoundError(2, "gone")):
                with patch("p7m_viewer.QInputDialog.getItem", side_effect=lambda p, t, l, items, *a, **k: (items[0], True)), \
                     patch("p7m_viewer.QFileDialog.getSaveFileName", return_value=(os.path.join(os.environ.get("TEMP", "."), "x.p7m"), "")), \
                     patch("p7m_viewer.os.replace", side_effect=error), \
                     patch("p7m_viewer.QMessageBox.critical", side_effect=lambda *a, **k: messages.append(a[2])):
                    window.export_payload()
            self.assertIn("permette di scrivere", messages[0])
            self.assertIn("Spazio su disco", messages[1])
            self.assertIn("non esiste", messages[2])
        finally:
            window.close()

    def test_salvare_l_originale_sopra_se_stesso_non_lo_tocca(self):
        source = os.path.join(FIX, "semplice.pdf.p7m")
        before = read("semplice.pdf.p7m")
        with patch.object(P7MViewerWindow, "check_for_updates"):
            window = P7MViewerWindow()
        try:
            window._latest_load = source
            window._display_file(source, P7MDecoder.decode_file(source))
            with patch("p7m_viewer.QInputDialog.getItem", side_effect=lambda p, t, l, items, *a, **k: (items[0], True)), \
                 patch("p7m_viewer.QFileDialog.getSaveFileName", return_value=(source, "")), \
                 patch("p7m_viewer.QMessageBox.information") as info:
                window.export_payload()
            info.assert_called_once()
            self.assertEqual(read("semplice.pdf.p7m"), before)
        finally:
            window.close()


if __name__ == "__main__":
    unittest.main()
