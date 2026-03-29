"""
Optional: use pyespn to load a full league season schedule into memory.

The iOS app reads per-team JSON from the same ESPN site API this library uses.
Run: python pyespn_example.py
"""

from pyespn import PYESPN


def main() -> None:
    season = 2025
    espn = PYESPN("nfl")
    espn.load_season_schedule(season=season, load_postseason=True)
    print(f"Loaded NFL schedule artifacts for season {season}.")
    print(f"Teams available: {len(espn.teams)}")


if __name__ == "__main__":
    main()
