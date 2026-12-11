"""App version, as shown to the user."""
from pathlib import Path

# Version of the source tree. Builds add a date and build number to it.
BASE_VERSION = "1.7.2"

# Written next to the app by build/build_appimage.sh; absent in a source checkout.
_BUILD_VERSION_FILE = Path(__file__).resolve().parent.parent / 'VERSION'


def get_full_version():
    """Full build version, e.g. "1.7.2-2026-12-11-32", matching the release name."""
    try:
        version = _BUILD_VERSION_FILE.read_text(encoding='utf-8').strip()
    except OSError:
        version = ''
    return version or f"{BASE_VERSION}-source"
