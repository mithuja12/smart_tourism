# Smart Tourism

Which places in Kodaikanal are quiet right now, when the others will be, and how
to fit them into a trip with less waiting.

- `frontend/` - Flutter app (web and mobile)
- `backend/` - FastAPI service, with Postgres for regions and places

## Backend

    cd backend
    python -m venv venv
    venv\Scripts\activate
    pip install -r requirements-dev.txt
    copy .env.example .env        # then fill in the keys
    python -m db.seed             # only when DATABASE_URL is set
    uvicorn main:app --reload

Run the tests with `pytest`. Set `TEST_DATABASE_URL` to an empty Postgres
database to include the database tests.

Without `DATABASE_URL`, places are read from `backend/data/places.json`.
To add a town, add it to that file, then run `python -m db.fetch_travel_times`
and `python -m db.seed`.

Trip plans come from `/plan`, for example
`/plan?region=kodaikanal&start_date=2027-01-09&days=2`. Add `start_lat`, `start_lon`, `day_start`
and `day_end` to plan from a hotel and set daily hours. The answer includes a
`comparison` with the same trip driven nearest place first, which the app shows
side by side. `/now` and `/tourism` include a `better_hour` for busy places. `/search` finds hotels
through OpenStreetMap's Nominatim (at most one request per second).
API docs are at `/docs`.

## Frontend

    cd frontend
    flutter pub get
    flutter run -d chrome --dart-define=API_URL=http://localhost:8000

### Accounts

Anyone can sign up with an email address or Google, through Supabase Auth.
Signed-in users can save trips and favourite places. Guests can use everything
else. Without these settings the sign-in page says accounts are not connected.

- Supabase: under Authentication, URL Configuration, set the Site URL to the
  live site and add any local address to the redirect URLs. Otherwise links in
  confirmation emails open a page that does not exist.
- Backend: set `SUPABASE_URL=https://YOUR-PROJECT.supabase.co`.
- App: add `--dart-define=SUPABASE_URL=...` and
  `--dart-define=SUPABASE_KEY=...` (the publishable key, which is meant to be
  public), and `--dart-define=GOOGLE_SIGN_IN=true` once Google is enabled in
  Supabase.

## Data quality

| Data | Source | Real? |
| --- | --- | --- |
| Places, locations, roads | OpenStreetMap | Yes |
| Weather and forecast | OpenWeather | Yes, live |
| Public holidays | `holidays` library | Yes |
| Visitor waiting times | Reports in the app | Yes, but unverified |
| Parking locations | OpenStreetMap (`data/parking.json`) | Yes, but incomplete |
| How hard parking is | Reports in the app | Yes, but unverified |
| Crowd, waiting | Rules in `crowd_service.py` | **Estimates** |
| Opening hours, popularity | Entered by hand | **Not confirmed** |


Weather is live. Crowd and waiting time are rule-based estimates, not
measurements. Free parking spaces are not counted anywhere, so the app shows only
the nearest mapped parking (within 500 m) and what visitors reported
(`POST /parking-reports`). Visitors can report how long they waited (`POST /reports`, needs
Postgres). Reports gradually correct the estimate for that place and time of
day. They are anonymous and unverified, so the result is still an estimate. Holiday dates are real, but how much they
and the seasons in `places.json` raise the crowd is assumed. Opening hours are
unverified, and driving times include an assumed
allowance for traffic. Place locations and driving times come from OpenStreetMap
(© OpenStreetMap contributors, ODbL).

Photos in `frontend/assets/places/` are from Wikimedia Commons under Creative
Commons licences. Authors and links are in `frontend/lib/photo_list.dart` and
in the app under "Photo credits". Places without a confirmed photo show a drawing.

`generate_dataset.py`, `train_model.py`, `models/` and
`data/crowd_data.csv` belong to the earlier model, which was trained on random
data and is no longer used by the API.
