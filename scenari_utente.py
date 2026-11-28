"""Prova "da utente" di P7M Viewer PA su file reali firmati con openssl.

Uso:  python scenari_utente.py CARTELLA_CAMPIONI
Per ogni campione simula: apertura (con password se serve), scelte offerte da
"Esporta Contenuto", salvataggio di ogni scelta e verifica dei byte salvati.
Non scrive nulla fuori da una cartella temporanea.
"""
import os
import sys
import tempfile
from io import BytesIO
from unittest.mock import patch

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PySide6.QtWidgets import QApplication, QMessageBox, QCheckBox
from pypdf import PdfReader

from p7m_decoder import P7MDecoder
import p7m_viewer
from p7m_viewer import P7MViewerWindow

PASSWORD = "segreto"


def classify(label: str) -> str:
    low = label.lower()
    if "senza password" in low:
        return "senza_password"
    if "originale" in low or "così com" in low or "firmato" in low:
        return "originale"
    return "estratto"


def run(path: str, expected_plain: bytes | None, password: str | None = None, cancel_password=False):
    """Restituisce un dizionario con l'esito osservato dal punto di vista dell'utente."""
    app = QApplication.instance() or QApplication([])
    out = {"file": os.path.basename(path), "prompts": 0, "errore": None, "scelte": [], "salvati": {}, "vista": None}
    errors = []
    attempts = [password] if isinstance(password, str) else list(password or [])
    with patch.object(P7MViewerWindow, "check_for_updates"):
        window = P7MViewerWindow()
    try:
        res = P7MDecoder.decode_file(path)

        def fake_text(*a, **k):
            out["prompts"] += 1
            if cancel_password or not attempts:
                return ("", False)
            return (attempts.pop(0), True)

        with patch("p7m_viewer.QInputDialog.getText", side_effect=fake_text), \
             patch("p7m_viewer.QMessageBox.critical", side_effect=lambda *a, **k: errors.append(a[2] if len(a) > 2 else "")), \
             patch("p7m_viewer.QMessageBox.warning", side_effect=lambda *a, **k: errors.append(a[2] if len(a) > 2 else "")):
            window._latest_load = path
            window._display_file(path, res)
        if errors:
            out["errore"] = errors[0]
            return out
        out["vista"] = window.view_stack.currentWidget().objectName() or type(window.view_stack.currentWidget()).__name__
        out["pagine"] = window.pdf_document.pageCount()
        out["badge"] = window.lbl_badge_text.text()
        if not window.btn_export.isEnabled():
            out["scelte"] = []
            return out
        offered = {}

        def grab(parent, title, label, items, *a, **k):
            offered["items"] = list(items)
            return (items[0], False)

        with patch("p7m_viewer.QInputDialog.getItem", side_effect=grab), \
             patch("p7m_viewer.QFileDialog.getSaveFileName", return_value=("", "")):
            window.export_payload()
        out["scelte"] = offered.get("items", [])
        labels = out["scelte"] or ["(una sola scelta, nessuna domanda) copia così com'è"]
        for label in labels:
            kind = classify(label)
            with tempfile.TemporaryDirectory() as folder:
                seen = {}

                def fake_save(parent, title, default, *a, **k):
                    seen["default"] = default
                    return (os.path.join(folder, default), "")

                with patch("p7m_viewer.QInputDialog.getItem", return_value=(label, True)), \
                     patch("p7m_viewer.QFileDialog.getSaveFileName", side_effect=fake_save), \
                     patch("p7m_viewer.QMessageBox.information"), \
                     patch("p7m_viewer.QMessageBox.exec", return_value=QMessageBox.Ok), \
                     patch("p7m_viewer.QCheckBox.isChecked", return_value=True), \
                     patch("p7m_viewer.QMessageBox.critical", side_effect=lambda *a, **k: seen.__setitem__("errore", a[2])), \
                     patch("p7m_viewer.QMessageBox.warning", side_effect=lambda *a, **k: seen.__setitem__("errore", a[2])):
                    window.export_payload()
                target = os.path.join(folder, seen.get("default", "?"))
                info = {"nome": seen.get("default"), "errore": seen.get("errore")}
                if os.path.isfile(target):
                    data = open(target, "rb").read()
                    if kind == "originale":
                        info["ok"] = data == open(path, "rb").read()
                    elif kind == "estratto":
                        info["ok"] = None if expected_plain is None else data == expected_plain
                    else:
                        r = PdfReader(BytesIO(data))
                        info["ok"] = (not r.is_encrypted) and len(r.pages) >= 1
                out["salvati"][label + " [" + kind + "]"] = info
        return out
    finally:
        window.close()


def main(folder: str):
    def plain(name):
        p = os.path.join(folder, name)
        return open(p, "rb").read() if os.path.exists(p) else None

    cases = [
        # (file, atteso estratto, password)
        ("semplice.pdf.p7m", "semplice.pdf", None),
        ("restr_aes256.pdf.p7m", "restr_aes256.pdf", None),
        ("restr_aes128.pdf.p7m", "restr_aes128.pdf", None),
        ("restr_rc4.pdf.p7m", "restr_rc4.pdf", None),
        ("password_aes256.pdf.p7m", "password_aes256.pdf", PASSWORD),
        ("password_rc4.pdf.p7m", "password_rc4.pdf", PASSWORD),
        ("password_aes256.pdf.p7m", "password_aes256.pdf", "sbagliata"),
        ("base64_pec.pdf.p7m", "semplice.pdf", None),
        ("pem_gmail.pdf.p7m", "semplice.pdf", None),
        ("doppia.pdf.p7m.p7m", "semplice.pdf", None),
        ("doppia_password.pdf.p7m.p7m", "password_aes256.pdf", PASSWORD),
        ("IT01234567890_00001.xml.p7m", "fattura.xml", None),
        ("foto.jpg.p7m", "foto.jpg", None),
        ("lettera.docx.p7m", "lettera.docx", None),
        ("parola_encrypt.pdf.p7m", "parola_encrypt.pdf", None),
        ("Verbale n°3 – Comune di Città (copia).pdf.p7m", "semplice.pdf", None),
        ("CONTRATTO FINALE.PDF.P7M", "semplice.pdf", None),
        ("relazione.finale.v2.pdf.p7m", "semplice.pdf", None),
        ("senza_estensione", "semplice.pdf", None),
        ("nome_senza_ext_interna.p7m", "semplice.pdf", None),
        ("grande.pdf.p7m", "grande.pdf", None),
        ("corrotto_troncato.pdf.p7m", None, None),
        ("corrotto_bytes.pdf.p7m", None, None),
        ("manomesso.pdf.p7m", None, None),
        ("finto.p7m", None, None),
        ("vuoto.p7m", None, None),
        # file aperti direttamente, senza busta
        ("semplice.pdf", "semplice.pdf", None),
        ("restr_aes256.pdf", "restr_aes256.pdf", None),
        ("restr_rc4.pdf", "restr_rc4.pdf", None),
        ("password_aes256.pdf", "password_aes256.pdf", PASSWORD),
        ("parola_encrypt.pdf", "parola_encrypt.pdf", None),
        ("fattura.xml", "fattura.xml", None),
    ]
    app = QApplication.instance() or QApplication([])
    for name, plain_name, pw in cases:
        p = os.path.join(folder, name)
        r = run(p, plain(plain_name) if plain_name else None, pw)
        tag = f"{name}" + (f"  (password {'giusta' if pw == PASSWORD else 'errata, poi annulla'})" if pw else "")
        print("=" * 90)
        print(tag)
        print(f"  vista={r.get('vista')} pagine={r.get('pagine')} richieste_password={r['prompts']} badge={r.get('badge')}")
        if r["errore"]:
            print(f"  ERRORE MOSTRATO: {r['errore']!r}")
        for lab in r["scelte"]:
            print(f"  scelta: {lab}")
        for lab, info in r["salvati"].items():
            print(f"    -> {lab}: file '{info['nome']}' ok={info.get('ok')} err={info['errore']}")


if __name__ == "__main__":
    main(sys.argv[1])
