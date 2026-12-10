# Design

## Context

`TodayPresenter.current(snapshot:now:)` picks the center sample's hour whose start is at or before now. WeatherKit's hourly temperature is the value at the hour's start, so on a morning that warms 2–4 °F (1–2 °C) an hour, "Air now" can sit well behind. WeatherKit's `CurrentWeather` is measured or nowcast for the moment of the request, with its own `date`.

## Decisions

- **Same request, more data.** `WeatherService.weather(for:including:)` takes several datasets in one call, and WeatherKit bills per call. `WeatherKitProvider.forecast` adds `.current` for every point, because the provider doesn't know which point is the center, and a point fetch is one call either way. Only the center's value is shown.
- **Model.** `NowConditions` in VerdictEngine, `asOf`, plus `temperature` and `feelsLike` in °C, both optional. `PointForecast.now` and `SampleForecast.now` are optional, default nil, and synthesized `Codable` decodes older caches without them.
- **60-minute rule.** Current conditions are shown when `asOf` is no more than 60 minutes before now and no more than 5 minutes after. Otherwise, and when there are none, the presenter falls back to the current hour's forecast. That stops a cached reading from hours ago from passing as "now". Each value falls back on its own: a reading with no feels-like takes the hour's feels-like.
- **Fixture.** `FixtureProvider` gives no current conditions, because it has no clock to measure them against. Fixture builds keep showing the current hour's forecast, and UI tests stay as they are. Presentation tests cover the measured case.

## WeatherKit request count

No change: 0 extra requests per refresh.

## Risks

- WeatherKit can return current conditions without a feels-like in some regions. The per-value fallback handles that.
