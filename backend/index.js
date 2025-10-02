const express = require('express');
const sql = require('mssql');
const cors = require('cors');
const app = express();
const http = require('http');
const { Server } = require('socket.io');
const userSockets = new Map();      // username -> socket.id
const socketUsers = new Map();
// Middleware
app.use(express.json());
app.use(cors());

// SQL Server configuration
const config = {
  user: 'sa',
  password: 'Taiduc@12345678',
  server: 'localhost',  // Fix: Add escaped backslash
  port: 1433,
  database: 'VideoCall',
  options: {
    encrypt: false,
    trustServerCertificate: true,
  },
  pool: {
    max: 10,
    min: 0,
    idleTimeoutMillis: 30000,
  },
};

// Register endpoint
const poolPromise = new sql.ConnectionPool(config)
  .connect()
  .then(pool => {
    console.log('✅ Connected to SQL Server');
    return pool;
  })
  .catch(err => {
    console.error('❌ Database Connection Failed!', err);
    throw err;
  });

const server = http.createServer(app);
const io = new Server(server, { cors: { origin: '*' } });

// socket.io basic handlers
io.on('connection', (socket) => {
  console.log('WS client connected', socket.id);

  socket.on('register_socket', (username) => {
    if (!username) return;
    userSockets.set(username, socket.id);
    socketUsers.set(socket.id, username);
    console.log(`Registered socket for ${username} => ${socket.id}`);
    // mark online in DB (optional safe-update)
    (async () => {
      try {
        const pool = await poolPromise;
        await pool.request().input('username', sql.NVarChar, username)
          .query('UPDATE Users SET is_online = 1, last_seen = GETDATE() WHERE username = @username');
        emitOnlineUsers();
      } catch (e) { console.error(e); }
    })();
  });

  socket.on('invite', (payload) => {
    // payload: { from, to }  where to is string or array
    try {
      const { from, to, room } = payload || {};
      if (!from || !to) return;
      if (Array.isArray(to)) {
        to.forEach(u => {
          const sid = userSockets.get(u);
          if (sid) io.to(sid).emit('incoming_invite', { from, room: room || null });
        });
      } else {
        const sid = userSockets.get(to);
        if (sid) io.to(sid).emit('incoming_invite', { from, room: room || null });
      }
    } catch (e) { console.error('invite error', e); }
  });

  socket.on('invite_response', (payload) => {
    // payload: { from, to, accept, room }
    try {
      const { from, to, accept, room } = payload || {};
      const sid = userSockets.get(to);
      if (sid) io.to(sid).emit('invite_response', { from, accept, room: room || null });
    } catch (e) { console.error('invite_response error', e); }
  });

  // Signaling: offer/answer/ice -> either target user or room
  ['offer', 'answer', 'ice'].forEach(eventName => {
    socket.on(eventName, (payload) => {
      try {
        // payload: { from, to, data, room? }
        const { from, to, data, room } = payload || {};
        if (room) {
          // broadcast to room (except sender)
          socket.to(room).emit(eventName, { from, data, room });
        } else if (to) {
          const sid = userSockets.get(to);
          if (sid) io.to(sid).emit(eventName, { from, data });
        }
      } catch (e) { console.error(`${eventName} relay error`, e); }
    });
  });

  socket.on('join_room', (payload) => {
    // payload: { username, room }
    try {
      const { username, room } = payload || {};
      if (room) {
        socket.join(room);
        console.log(`${username} joined room ${room}`);
        // optionally broadcast updated room members
        emitOnlineUsers();
      }
    } catch (e) { console.error('join_room error', e); }
  });

  socket.on('leave_room', (payload) => {
    const { username, room } = payload || {};
    if (room) {
      socket.leave(room);
      console.log(`${username} left room ${room}`);
      emitOnlineUsers();
    }
  });

  socket.on('disconnect', async () => {
    console.log('WS client disconnected', socket.id);
    const username = socketUsers.get(socket.id);
    if (username) {
      userSockets.delete(username);
      socketUsers.delete(socket.id);
      try {
        const pool = await poolPromise;
        await pool.request().input('username', sql.NVarChar, username)
          .query('UPDATE Users SET is_online = 0 WHERE username = @username');
        emitOnlineUsers();
      } catch (e) { console.error(e); }
    }
  });
});

// Helper: emit current online users
async function emitOnlineUsers() {
  try {
    const pool = await poolPromise;
    const result = await pool.request().query('SELECT username FROM Users WHERE is_online = 1');
    io.emit('users_online', result.recordset);
  } catch (e) {
    console.error('emitOnlineUsers error:', e);
  }
}

/* -------------------- Endpoints -------------------- */

// Test
app.get('/api/test', (req, res) => res.send('pong'));

// Register
app.post('/api/register', async (req, res) => {
  const { username, password } = req.body || {};
  if (!username || !password) return res.status(400).json({ message: 'Username and password required' });

  try {
    const pool = await poolPromise;

    const exists = await pool.request()
      .input('username', sql.NVarChar, username)
      .query('SELECT id FROM Users WHERE username = @username');

    if (exists.recordset.length > 0) {
      return res.status(409).json({ message: 'Username already exists' });
    }

    await pool.request()
      .input('username', sql.NVarChar, username)
      .input('password', sql.NVarChar, password) // TODO: hash password before storing
      .query('INSERT INTO Users (username, password, is_online, last_seen) VALUES (@username, @password, 0, GETDATE())');

    return res.status(201).json({ message: 'User registered successfully' });
  } catch (err) {
    console.error('Register error:', err);
    return res.status(500).json({ message: 'Server error' });
  }
});

// Login - validate credentials and set online
app.post('/api/login', async (req, res) => {
  const { username, password } = req.body || {};
  if (!username || !password) return res.status(400).json({ message: 'Username and password required' });

  try {
    const pool = await poolPromise;

    const result = await pool.request()
      .input('username', sql.NVarChar, username)
      .input('password', sql.NVarChar, password)
      .query('SELECT id, username FROM Users WHERE username = @username AND password = @password');

    if (result.recordset.length === 0) {
      return res.status(401).json({ message: 'Invalid credentials' });
    }

    // mark online and update last_seen
    await pool.request()
      .input('username', sql.NVarChar, username)
      .query('UPDATE Users SET is_online = 1, last_seen = GETDATE() WHERE username = @username');

    // broadcast update
    emitOnlineUsers();

    return res.status(200).json({ message: 'Login successful', username });
  } catch (err) {
    console.error('Login error:', err);
    return res.status(500).json({ message: 'Server error' });
  }
});

// Logout - set offline
app.post('/api/logout', async (req, res) => {
  const { username } = req.body || {};
  if (!username) return res.status(400).json({ message: 'Username required' });

  try {
    const pool = await poolPromise;
    await pool.request()
      .input('username', sql.NVarChar, username)
      .query('UPDATE Users SET is_online = 0 WHERE username = @username');

    emitOnlineUsers();
    return res.status(200).json({ message: 'Logged out' });
  } catch (err) {
    console.error('Logout error:', err);
    return res.status(500).json({ message: 'Server error' });
  }
});

// Get online users (exclude currentUser)
app.get('/api/users/online', async (req, res) => {
  const currentUser = req.query.currentUser || '';
  try {
    const pool = await poolPromise;
    const result = await pool.request()
      .input('currentUser', sql.NVarChar, currentUser)
      .query('SELECT username FROM Users WHERE is_online = 1 AND username <> @currentUser AND DATEDIFF(MINUTE, last_seen, GETDATE()) < 5');
    return res.status(200).json(result.recordset);
  } catch (err) {
    console.error('Get online users error:', err);
    return res.status(500).json({ message: 'Server error' });
  }
});

// Get all users (for legacy)
app.get('/api/users', async (req, res) => {
  try {
    const pool = await poolPromise;
    const result = await pool.request().query('SELECT username FROM Users');
    return res.status(200).json(result.recordset);
  } catch (err) {
    console.error('Get users error:', err);
    return res.status(500).json({ message: 'Server error' });
  }
});

// Ping endpoint to refresh last_seen
app.post('/api/ping', async (req, res) => {
  const { username } = req.body || {};
  if (!username) return res.status(400).json({ message: 'Username required' });
  try {
    const pool = await poolPromise;
    await pool.request()
      .input('username', sql.NVarChar, username)
      .query('UPDATE Users SET last_seen = GETDATE() WHERE username = @username');
    // optionally broadcast
    emitOnlineUsers();
    return res.status(200).json({ message: 'pong' });
  } catch (err) {
    console.error('Ping error:', err);
    return res.status(500).json({ message: 'Server error' });
  }
});

/* -------------------- Start server -------------------- */

const PORT = 3000;
server.listen(PORT, '0.0.0.0', () => {
  console.log(`Server is running on http://0.0.0.0:${PORT}`);
});