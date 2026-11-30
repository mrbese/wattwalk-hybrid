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
      console.error('App Check verification failed:', err);
      res.status(401).json({ error: 'Invalid App Check token' });
      return;
    }

    const apiKey = process.env.GOOGLE_SOLAR_API_KEY;
    if (!apiKey) {
      res.status(503).json({ error: 'GOOGLE_SOLAR_API_KEY secret is not configured' });
      return;
    }

    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const address = typeof body.address === 'string' ? body.address.trim() : '';
    const postalCode = typeof body.postalCode === 'string' ? body.postalCode.trim() : '';
    if (address.length > 256 || postalCode.length > 16) {
      res.status(400).json({ error: 'address or postalCode exceeds maximum allowed length' });
      return;
    }

    const hasLat = body.latitude !== undefined && body.latitude !== null;
    const hasLng = body.longitude !== undefined && body.longitude !== null;
    let lat = null;
    let lng = null;

    if (hasLat || hasLng) {
      if (
        typeof body.latitude !== 'number' ||
        typeof body.longitude !== 'number' ||
        !Number.isFinite(body.latitude) ||
        !Number.isFinite(body.longitude) ||
        Math.abs(body.latitude) > 90 ||
        Math.abs(body.longitude) > 180
      ) {
        res.status(400).json({ error: 'Invalid latitude/longitude coordinates' });
        return;
      }
      lat = body.latitude;
      lng = body.longitude;
    } else if (!address && !postalCode) {
      res.status(400).json({ error: 'Provide either coordinates or address/postalCode' });
      return;
    }

    try {
      if (lat === null || lng === null) {
        const query = encodeURIComponent(`${address}, Los Angeles, CA ${postalCode}`.trim());
        const geoUrl = `https://maps.googleapis.com/maps/api/geocode/json?address=${query}&key=${encodeURIComponent(apiKey)}`;
        const geoResp = await fetch(geoUrl, { signal: AbortSignal.timeout(10000) });
        if (!geoResp.ok) {
          res.status(502).json({ error: `Geocoding upstream error (HTTP ${geoResp.status})` });
          return;
        }
        const geoJson = await geoResp.json();
        const loc = geoJson?.status === 'OK' ? geoJson?.results?.[0]?.geometry?.location : null;
        if (loc && Number.isFinite(loc.lat) && Number.isFinite(loc.lng)) {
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
        const solarResp = await fetch(solarUrl, { signal: AbortSignal.timeout(10000) });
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
      console.error('Solar API proxy failure:', err);
      res.status(502).json({ error: 'Solar API proxy failure' });
    }
  }
);
