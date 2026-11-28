"""Export an unlocked PDF copy without modifying the signed source bytes."""
from io import BytesIO
from pypdf import PdfReader, PdfWriter, PasswordType


def unlocked_copy(payload: bytes, password: str) -> bytes:
    reader = PdfReader(BytesIO(payload))
    if reader.is_encrypted and not reader.decrypt(password):
        raise ValueError("Password errata. Riapri il PDF e riprova.")
    writer = PdfWriter(clone_from=reader)
    output = BytesIO()
    writer.write(output)
    result = output.getvalue()
    check = PdfReader(BytesIO(result))
    if check.is_encrypted or len(check.pages) != len(reader.pages):
        raise ValueError("La copia senza password non ha superato la verifica.")
    return result


def pdf_encryption_state(payload: bytes) -> str:
    """Stato reale della cifratura letto dal motore PDF, non da una ricerca di testo.

    "none"          il PDF non è cifrato (anche se contiene la parola /Encrypt nel testo)
    "restrictions"  cifrato ma si apre senza password (solo limiti di stampa/copia/modifica)
    "password"      cifrato e serve una password per aprirlo
    "unknown"       il file non è leggibile come PDF
    """
    try:
        reader = PdfReader(BytesIO(payload))
        if not reader.is_encrypted:
            return "none"
        return "password" if reader.decrypt("") == PasswordType.NOT_DECRYPTED else "restrictions"
    except Exception:
        return "unknown"


def pdf_requires_password(payload: bytes) -> bool:
    """True solo se il PDF non si apre senza password."""
    return pdf_encryption_state(payload) == "password"
