"""Normalize retired Scryfall CDN JPEG image variants without changing identity.

The current normal/JPEG and PNG endpoints remain available. Only known retired
variants on the exact HTTPS CDN are replaced; preserve face, UUID and query.
"""
import re

_LEGACY_URL = re.compile(
    r'(https://cards\.scryfall\.io(?::443)?/)'
    r'(small|large|border_crop|art_crop)'
    r'(/(?:front|back)/([0-9a-f])/([0-9a-f])/([0-9a-f]{8}-[0-9a-f]{4}-'
    r'[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}))'
    r'\.jpg([?#][^\s]*)?'
)

_VARIANTS = {
    'small': 'thumb',
    'large': 'display',
    'border_crop': 'crop',
    'art_crop': 'art',
}


def normalize_scryfall_artwork_url(url: str) -> str:
    match = _LEGACY_URL.fullmatch(url)
    if match is None:
        return url
    base, kind, path, first, second, card_id, suffix = match.groups()
    if not card_id.startswith(first + second):
        return url
    return f'{base}{_VARIANTS[kind]}{path}.webp{suffix or ""}'
