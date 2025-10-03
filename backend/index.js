const express = require('express');
const sql = require('mssql');
const cors = require('cors');
const app = express();
const http = require('http');
const { Server } = require('socket.io');
const userSockets = new Map();      // username -> socket.id
const socketUsers = new Map();
const activeRooms = new Map(); 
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
  console.log('🔌 Client connected:', socket.id);

  // Register user's socket
  socket.on('register_socket', async (username) => {
    if (!username) return;
    
    // Update socket mappings
    userSockets.set(username, socket.id);
    socketUsers.set(socket.id, username);
    
    try {
      const pool = await poolPromise;
      await pool.request()
        .input('username', sql.NVarChar, username)
        .query(`
          UPDATE Users 
          SET is_online = 1, last_seen = GETDATE() 
          WHERE username = @username
        `);
      
      await emitOnlineUsers();
      console.log(`👤 ${username} registered socket ${socket.id}`);
    } catch (err) {
      console.error('Register socket error:', err);
    }
  });

  socket.on('invite', (payload) => {
    const { from, to, roomId } = payload || {};
    if (!from || !to || !roomId) return;

    try {
      // Create/update room info
      if (!activeRooms.has(roomId)) {
        activeRooms.set(roomId, new Set([from]));
      }

      // Send invite to each target user
      const targets = Array.isArray(to) ? to : [to];
      targets.forEach(target => {
        const targetSocketId = userSockets.get(target);
        if (targetSocketId) {
          io.to(targetSocketId).emit('incoming_invite', { 
            from, 
            roomId,
            participants: Array.from(activeRooms.get(roomId))
          });
        }
      });

      console.log(`📞 ${from} invited ${targets.join(', ')} to room ${roomId}`);
    } catch (err) {
      console.error('Invite error:', err);
    }
  });

  // Handle invitation responses
  socket.on('invite_response', (payload) => {
    const { from, to, accept, roomId } = payload || {};
    if (!from || !to || !roomId) return;

    try {
      const targetSocketId = userSockets.get(to);
      if (targetSocketId) {
        if (accept) {
          activeRooms.get(roomId)?.add(from);
        }
        
        io.to(targetSocketId).emit('invite_response', { 
          from, 
          accept, 
          roomId,
          participants: Array.from(activeRooms.get(roomId) || [])
        });
      }

      console.log(`${from} ${accept ? 'accepted' : 'declined'} invite from ${to} for room ${roomId}`);
    } catch (err) {
      console.error('Invite response error:', err);
    }
  });

  // Handle WebRTC signaling
  ['offer', 'answer', 'ice'].forEach(event => {
    socket.on(event, (payload) => {
      const { from, to, data, roomId } = payload || {};
      if (!from || (!to && !roomId) || !data) return;

      try {
        if (roomId) {
          // Broadcast to room (except sender)
          socket.to(roomId).emit(event, { from, data, roomId });
        } else {
          // Direct message to specific user
          const targetSocketId = userSockets.get(to);
          if (targetSocketId) {
            io.to(targetSocketId).emit(event, { from, data });
          }
        }
      } catch (err) {
        console.error(`${event} relay error:`, err);
      }
    });
  });

  // Room management
  socket.on('join_room', (payload) => {
    const { username, roomId } = payload || {};
    if (!username || !roomId) {
      console.error('❌ Invalid join_room payload:', payload);
      return;
    }

    try {
      // Join socket.io room
      socket.join(roomId);
      
      // Add to active rooms if not exists
      if (!activeRooms.has(roomId)) {
        activeRooms.set(roomId, new Set());
      }
      activeRooms.get(roomId).add(username);
      
      // Get current participants
      const participants = Array.from(activeRooms.get(roomId));
      
      // Notify others in room
      socket.to(roomId).emit('user_joined', { 
        username,
        participants
      });

      console.log(`➡️ ${username} joined room ${roomId}`);
      console.log(`👥 Room ${roomId} participants:`, participants);
    } catch (err) {
      console.error('❌ Join room error:', err);
    }
  });

  socket.on('leave_room', (payload) => {
    const { username, roomId } = payload || {};
    if (!username || !roomId) return;

    try {
      socket.leave(roomId);
      const room = activeRooms.get(roomId);
      
      if (room) {
        room.delete(username);
        
        // Clean up empty rooms
        if (room.size === 0) {
          activeRooms.delete(roomId);
          console.log(`🗑️ Deleted empty room ${roomId}`);
        } else {
          // Notify remaining members
          socket.to(roomId).emit('user_left', { 
            username,
            participants: Array.from(room)
          });
        }
      }

      console.log(`⬅️ ${username} left room ${roomId}`);
    } catch (err) {
      console.error('❌ Leave room error:', err);
    }
  });

  // Handle disconnections
  socket.on('disconnect', async () => {
    const username = socketUsers.get(socket.id);
    if (!username) return;

    try {
      // Clean up socket mappings
      userSockets.delete(username);
      socketUsers.delete(socket.id);

      // Update user status in database
      const pool = await poolPromise;
      await pool.request()
        .input('username', sql.NVarChar, username)
        .query('UPDATE Users SET is_online = 0 WHERE username = @username');

      // Remove from all rooms
      activeRooms.forEach((participants, roomId) => {
        if (participants.delete(username)) {
          socket.to(roomId).emit('user_left', { 
            username,
            participants: Array.from(participants)
          });
        }
      });

      await emitOnlineUsers();
      console.log(`👋 ${username} disconnected`);
    } catch (err) {
      console.error('Disconnect cleanup error:', err);
    }
  });
});

// Helper function to broadcast online users
async function emitOnlineUsers() {
  try {
    const pool = await poolPromise;
    const result = await pool.request().query(`
      SELECT username 
      FROM Users 
      WHERE is_online = 1 
      AND DATEDIFF(MINUTE, last_seen, GETDATE()) < 5
    `);
    io.emit('users_online', result.recordset);
  } catch (err) {
    console.error('Emit online users error:', err);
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