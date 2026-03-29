"""
FanTracker schedule proxy: returns ESPN site API schedule JSON for a team.

This uses the same public endpoints the iOS app and pyespn hit. Run:

  pip install -r requirements.txt
  uvicorn main:app --reload --host 0.0.0.0 --port 8765

Point the app’s Info.plist `FANTRACKER_SCHEDULE_BASE_URL` to
http://YOUR_MAC_IP:8765 (simulator) after starting this server.
"""

from __future__ import annotations

import httpx
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware

app = FastAPI(title="FanTracker Schedule Proxy")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

LEAGUE_PATHS = {
    "nfl": "football/nfl",
    "nba": "basketball/nba",
    "mlb": "baseball/mlb",
    "nhl": "hockey/nhl",
}


@app.get("/schedule/{league}/{team_id}")
async def team_schedule(league: str, team_id: str):
    path = LEAGUE_PATHS.get(league.lower())
    if not path:
        raise HTTPException(status_code=400, detail="Unknown league")
    url = (
        "https://site.api.espn.com/apis/site/v2/sports/"
        f"{path}/teams/{team_id}/schedule"
    )
    async with httpx.AsyncClient(timeout=30.0) as client:
        r = await client.get(url)
    if r.status_code != 200:
        raise HTTPException(status_code=r.status_code, detail="ESPN request failed")
    return r.json()
