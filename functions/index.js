const { onRequest } = require('firebase-functions/v2/https');
const { initializeApp } = require('firebase-admin/app');
const { getAppCheck } = require('firebase-admin/app-check');

initializeApp();

/**
 * App-Check-protected HTTPS Cloud Function proxy for Google Maps Solar API
 * (`solar.googleapis.com/v1/buildingInsights:findClosest`), keeping the Maps API key
 * strictly out of the public iOS repository and client binary.
 */
exports.screenRooftopSolar = onRequest(
  {
    region: 'us-central1',
    cors: false,
    secrets: ['GOOGLE_SOLAR_API_KEY'],
  },
  async (req, res) => {
    if (req.method !== 'POST') {
      res.status(405).json({ error: 'Method not allowed' });
      return;
    }

    const appCheckToken = req.header('X-Firebase-AppCheck');
    if (!appCheckToken) {
      res.status(401).json({ error: 'Missing X-Firebase-AppCheck header' });
      return;
    }

    try {
      await getAppCheck().verifyToken(appCheckToken, { consume: true });
    } catch (err) {
      res.status(401).json({ error: 'Invalid App Check token', detail: String(err) });
      return;
    }

    const apiKey = process.env.GOOGLE_SOLAR_API_KEY;
    if (!apiKey) {
      res.status(503).json({ error: 'GOOGLE_SOLAR_API_KEY secret is not configured' });
      return;
    }

    const { address = '', postalCode = '', latitude, longitude } = req.body || {};
    let lat = typeof latitude === 'number' ? latitude : null;
    let lng = typeof longitude === 'number' ? longitude : null;

    try {
      if (lat === null || lng === null) {
        const query = encodeURIComponent(`${address}, Los Angeles, CA ${postalCode}`.trim());
        const geoUrl = `https://maps.googleapis.com/maps/api/geocode/json?address=${query}&key=${encodeURIComponent(apiKey)}`;
        const geoResp = await fetch(geoUrl);
        const geoJson = await geoResp.json();
        const loc = geoJson?.status === 'OK' ? geoJson?.results?.[0]?.geometry?.location : null;
        if (loc && typeof loc.lat === 'number' && typeof loc.lng === 'number') {
          lat = loc.lat;
          lng = loc.lng;
        } else {
          res.status(422).json({
            error: `Unable to geocode building address for Solar API (status=${geoJson?.status || 'UNKNOWN'})`,
          });
          return;
        }
      }

      let solarJson = null;
      for (const quality of ['HIGH', 'MEDIUM']) {
        const solarUrl =
          `https://solar.googleapis.com/v1/buildingInsights:findClosest` +
          `?location.latitude=${encodeURIComponent(String(lat))}` +
          `&location.longitude=${encodeURIComponent(String(lng))}` +
          `&requiredQuality=${quality}` +
          `&key=${encodeURIComponent(apiKey)}`;
        const solarResp = await fetch(solarUrl);
        if (solarResp.ok) {
          solarJson = await solarResp.json();
          break;
        }
      }

      if (!solarJson || !solarJson.solarPotential) {
        res.status(404).json({ error: 'No Google Solar API buildingInsights found for location' });
        return;
      }

      const sp = solarJson.solarPotential;
      const groundMeters2 = Number(sp.wholeRoofStats?.groundAreaMeters2 || 0);
      const maxArrayMeters2 = Number(sp.maxArrayAreaMeters2 || 0);
      const configs = Array.isArray(sp.solarPanelConfigs) ? sp.solarPanelConfigs : [];
      const bestConfig = configs.length > 0 ? configs[configs.length - 1] : null;
      const imageryDateObj = solarJson.imageryDate || {};
      const imageryDate = imageryDateObj.year
        ? `${imageryDateObj.year}-${String(imageryDateObj.month || 1).padStart(2, '0')}-${String(imageryDateObj.day || 1).padStart(2, '0')}`
        : 'Recent';

      res.status(200).json({
        roofGroundAreaSqFt: Math.round(groundMeters2 * 10.7639),
        maxArrayAreaSqFt: Math.round(maxArrayMeters2 * 10.7639),
        maxArrayPanelsCount: Number(sp.maxArrayPanelsCount || bestConfig?.panelsCount || 0),
        maxSunshineHoursPerYear: Number(sp.maxSunshineHoursPerYear || 0),
        yearlyEnergyDcKWh: Number(bestConfig?.yearlyEnergyDcKwh || 0),
        carbonOffsetKgPerMWh: Number(sp.carbonOffsetFactorKgPerMwh || 285),
        imageryQuality: String(solarJson.imageryQuality || 'HIGH'),
        imageryDate,
      });
    } catch (err) {
      res.status(502).json({ error: 'Solar API proxy failure', detail: String(err) });
    }
  }
);
