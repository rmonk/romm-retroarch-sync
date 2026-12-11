"""Display titles for games.

A game's 'name' is its filename without extension. It doubles as the local
folder name and as a selection key, so it has to stay that way. For arcade-style
sets that filename is a short code ("alpham2"), so anything shown to the user
goes through get_game_title(), which prefers the title from RomM.
"""
import re

# "(USA)", "[!]" and similar filename tags
_TAG_PATTERN = re.compile(r'\([^()]*\)|\[[^\[\]]*\]')


def get_game_title(game, default='Unknown'):
    """Title to show for a game.

    Region/revision tags from the filename are kept, because RomM's title drops
    them and they are what tells two versions of the same game apart.
    """
    game = game or {}
    # Variants carry a ready-made title, see get_variant_title()
    if game.get('title'):
        return game['title']

    name = game.get('name') or ''
    title = (game.get('romm_data') or {}).get('name')
    if not title:
        return name or default

    tags = [t for t in _TAG_PATTERN.findall(name) if t.lower() not in title.lower()]
    return ' '.join([title, *tags])


def get_variant_title(romm_name, file_stem):
    """Title for one of several grouped versions of a game.

    Versions share a RomM title, so a filename without tags is appended whole:
    "Alpha Mission II (alpham2p)".
    """
    title = get_game_title({'name': file_stem, 'romm_data': {'name': romm_name}})
    if romm_name and title == romm_name and file_stem and file_stem.lower() != romm_name.lower():
        return f"{title} ({file_stem})"
    return title


def title_sort_key(game):
    return get_game_title(game, default='').lower()


def has_romm_title(game):
    """False for entries cached before RomM titles were stored."""
    return 'name' in (game.get('romm_data') or {})
