"""Turns the facts we already have into friendly advice.

Gemini only words the advice. If it is unavailable for any reason, a simple
rule-based tip is returned so weather and crowd data still reach the user.
"""
import logging
import os

from google import genai
from google.genai import types

from services.place_service import is_open

log = logging.getLogger(__name__)

DEFAULT_MODEL = "gemini-3.5-flash-lite"
TIMEOUT_MS = 10_000


def get_ai_recommendation(place, now, crowd, weather):
    """Return (text, source), where source is "gemini" or "rules"."""
    api_key = os.getenv("GEMINI_API_KEY")
    if api_key:
        try:
            text = _ask_gemini(api_key, place, now, crowd, weather)
            if text:
                return text, "gemini"
            log.warning("Gemini returned an empty response")
        except Exception as exc:  # advice is optional, so never fail the request
            log.warning("Gemini unavailable (%s): %s", type(exc).__name__, exc)
    return _rule_based_tip(place, now, crowd, weather), "rules"


def _ask_gemini(api_key, place, now, crowd, weather):
    state = "open" if is_open(place, now) else "closed"
    prompt = f"""You are a practical local guide for {place["region"]}, India.

Place: {place["name"]}
Local time: {now:%A %H:%M}
Listed hours: {place["opens"]} to {place["closes"]}, so it is probably {state} now
Estimated crowd right now: {crowd["crowd_level"]}
Today is: {", ".join(crowd["busy_because"]) or "an ordinary weekday"}
Weather right now: {weather["description"]}, {weather["temperature"]} C

In at most 80 words, say whether it is worth going now, later today or, if it is
probably closed for the day, tomorrow. Never suggest going while it is closed.
Say that the listed hours should be checked if you mention them. Give one travel tip, and mention any weather precaution. The crowd level is an estimate,
so do not present it as a live measurement. Do not invent other opening hours, prices
or parking details. Plain text only, no markdown."""
    with genai.Client(
        api_key=api_key, http_options=types.HttpOptions(timeout=TIMEOUT_MS)
    ) as client:
        response = client.models.generate_content(
            model=os.getenv("GEMINI_MODEL") or DEFAULT_MODEL, contents=prompt
        )
    return (response.text or "").strip()


def _rule_based_tip(place, now, crowd, weather):
    if not is_open(place, now):
        return (
            f'{place["name"]} is probably closed now. Its listed hours are '
            f'{place["opens"]} to {place["closes"]}, but check them before you go.'
        )
    place = place["name"]
    level = crowd["crowd_level"]
    if level == "High":
        tip = f"{place} is usually busy at this time. Early morning is normally quieter."
    elif level == "Medium":
        tip = f"{place} usually has a moderate crowd at this time. Allow some extra time."
    else:
        tip = f"{place} is usually quiet at this time. Check that it is open before you go."

    condition = weather["condition"].lower()
    if condition in ("rain", "drizzle", "thunderstorm"):
        tip += " It is wet right now, so carry rain gear and watch for slippery paths."
    elif condition in ("mist", "fog", "haze"):
        tip += " Visibility is low, so drive slowly and expect limited views."
    elif weather["temperature"] < 15:
        tip += " It is cold right now, so carry a warm layer."
    return tip
