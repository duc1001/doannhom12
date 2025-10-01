const express = require('express');
const sql = require('mssql');
const cors = require('cors');
const app = express();
app.use(express.json());
app.use(cors());
// Cấu hình kết nối SQL Server
const config = {
  user: 'sa',
  password: 'Taiduc@12345678',
  server: 'LAPTOP-86JAE75C\SQLEXPRESS07', // hoặc IP server
  database: 'VideoCall',
  options: {
    encrypt: false, // true nếu dùng Azure
    trustServerCertificate: true,
  },
};

// Đăng ký
app.post('/api/register', async (req, res) => {
  const { username, password } = req.body;
  try {
    await sql.connect(config);
    const result = await sql.query`SELECT * FROM Users WHERE username = ${username}`;
    if (result.recordset.length > 0) {
      return res.status(400).json({ message: 'Tài khoản đã tồn tại' });
    }
    await sql.query`INSERT INTO Users (username, password) VALUES (${username}, ${password})`;
    res.json({ message: 'Đăng ký thành công' });
  } catch (err) {
    res.status(500).json({ message: 'Lỗi server', error: err.message });
  }
});

// Đăng nhập
app.post('/api/login', async (req, res) => {
  const { username, password } = req.body;
  try {
    await sql.connect(config);
    const result = await sql.query`SELECT * FROM Users WHERE username = ${username} AND password = ${password}`;
    if (result.recordset.length === 0) {
      return res.status(401).json({ message: 'Sai tài khoản hoặc mật khẩu' });
    }
    res.json({ message: 'Đăng nhập thành công', user: result.recordset[0] });
  } catch (err) {
    res.status(500).json({ message: 'Lỗi server', error: err.message });
  }
});

const PORT = 3000;
app.listen(PORT, '0.0.0.0', () => console.log(...`Server running on port ${PORT}`));
