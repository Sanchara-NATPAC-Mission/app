/** Needs a disposable Postgres in DATABASE_URL, with the schema pushed. It empties the tables. */
import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';

process.env.JWT_SECRET = 'test-secret';
process.env.ENCRYPTION_KEY = Buffer.alloc(32, 1).toString('base64');

const app = require('../src/app').default;
const { prisma } = require('../src/config/database');
const { emailService } = require('../src/services/emailService');
const { JWTUtils } = require('../src/utils/jwt');
const { PasswordUtils } = require('../src/utils/password');

emailService.sendSOSEmail = async () => {};

const makeUser = async (name: string) => {
  const user = await prisma.user.create({
    data: { email: `${name}@example.test`, username: name, password: await PasswordUtils.hash('Synthetic-pass1'), isVerified: true },
  });
  return { ...user, auth: { Authorization: `Bearer ${JWTUtils.generateToken(user, 'USER')}` } };
};
const makeAdmin = async (role: 'ADMIN' | 'SUPER_ADMIN') => {
  const admin = await prisma.admin.create({ data: { email: `${role.toLowerCase()}@example.test`, password: 'x', role } });
  return { Authorization: `Bearer ${JWTUtils.generateToken(admin, 'ADMIN')}` };
};
const startTrip = (user: any, body: object = { lat: 17.4, lng: 78.4 }) =>
  request(app).post('/api/trips/start-trip').set(user.auth).send(body);

before(async () => { await prisma.$connect(); });
after(async () => { await prisma.$disconnect(); });
beforeEach(async () => {
  await prisma.$executeRawUnsafe('TRUNCATE users, admins, trips, trip_points, trip_events, permission_logs, companion_contacts, sos_events CASCADE');
});

test('permission logs need a sign-in and belong to the signed-in user', async () => {
  const [mine, other] = [await makeUser('mine'), await makeUser('other')];
  const body = { deviceid: 'd1', permission: 'location', status: 'granted', userid: other.id };

  assert.equal((await request(app).post('/api/permissions/log').send(body)).status, 401);
  assert.equal((await request(app).get('/api/permissions/status?deviceid=d1')).status, 401);

  await request(app).post('/api/permissions/log').set(mine.auth).send(body);
  assert.equal((await prisma.permissionLog.findFirst()).userid, mine.id);
  const seen = await request(app).get('/api/permissions/status?deviceid=d1').set(other.auth);
  assert.equal(seen.body.data, null);
});

test('impossible coordinates are refused', async () => {
  const user = await makeUser('walker');
  assert.equal((await startTrip(user, { lat: 91, lng: 0 })).status, 400);
  assert.equal((await request(app).post('/api/sos').set(user.auth).send({ lat: 0, lng: 181 })).status, 400);
});

test('parallel starts leave one active trip', async () => {
  const user = await makeUser('walker');
  const results = await Promise.all([startTrip(user), startTrip(user), startTrip(user)]);
  assert.deepEqual(results.map((r) => r.status), [201, 201, 201]);
  assert.equal(await prisma.trip.count({ where: { userid: user.id, endedAt: null } }), 1);
});

test('streak and leaderboard work and never list email addresses', async () => {
  const user = await makeUser('walker');
  await startTrip(user);
  const streak = await request(app).get('/api/streak').set(user.auth);
  assert.equal(streak.status, 200);
  assert.equal(streak.body.data.currentStreakDays, 1);
  const board = await request(app).get('/api/leaderboard/weekly').set(user.auth);
  assert.equal(board.status, 200);
  assert.equal(board.body.data.items.length, 1);
  assert.ok(!JSON.stringify(board.body).includes('@example.test'));
});

test('admins see pseudonymous trips; super admins see the owner', async () => {
  const user = await makeUser('walker');
  const trip = (await startTrip(user)).body.data.trip;
  const [admin, superAdmin] = [await makeAdmin('ADMIN'), await makeAdmin('SUPER_ADMIN')];

  for (const url of ['/api/admin/analytics/trips', `/api/admin/analytics/trips/${trip.id}`]) {
    const limited = await request(app).get(url).set(admin);
    assert.equal(limited.status, 200);
    assert.ok(!JSON.stringify(limited.body).match(/walker|@example\.test/), url);
    const full = await request(app).get(url).set(superAdmin);
    assert.ok(JSON.stringify(full.body).includes('walker@example.test'), url);
  }
});

test('deleting an account needs the password and removes its data', async () => {
  const [user, bystander] = [await makeUser('leaver'), await makeUser('stayer')];
  const trip = (await startTrip(user)).body.data.trip;
  await request(app).post('/api/trips/ingest-location').set(user.auth).send({ tripId: trip.id, lat: 17.4, lng: 78.4 });
  await startTrip(bystander);

  assert.equal((await request(app).delete('/api/auth/account').set(user.auth).send({ password: 'wrong' })).status, 403);
  const done = await request(app).delete('/api/auth/account').set(user.auth).send({ password: 'Synthetic-pass1' });

  assert.equal(done.status, 200);
  assert.equal(await prisma.user.count(), 1);
  assert.equal(await prisma.trip.count(), 1);
  assert.equal(await prisma.tripPoint.count(), 0);
  assert.equal((await request(app).get('/api/trips').set(user.auth)).status, 401);
});

test('admin analytics report the trips that exist', async () => {
  const user = await makeUser('walker');
  const trip = (await startTrip(user)).body.data.trip;
  await request(app).post('/api/trips/ingest-location').set(user.auth).send({ tripId: trip.id, lat: 17.4, lng: 78.4 });
  const admin = await makeAdmin('ADMIN');

  const overview = await request(app).get('/api/admin/analytics/overview').set(admin);
  assert.equal(overview.status, 200);
  assert.equal(overview.body.data.timeseries.trips[0].trips, 1);
  assert.equal(overview.body.data.timeseries.activeUsers[0].users, 1);
  const heatmap = await request(app).get('/api/admin/analytics/heatmap').set(admin);
  assert.equal(heatmap.body.data.length, 1);
});
