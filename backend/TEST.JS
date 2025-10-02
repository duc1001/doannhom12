const sql = require("mssql");

const config = {
  user: "sa",
  password: "Taiduc@12345678",
  server: "localhost", // Thay bằng tên server hoặc IP nếu cần
  port: 1433,
  database: "VideoCall",
  options: {
    encrypt: false,
    trustServerCertificate: true
  }
};

sql.connect(config)
  .then(pool => {
    console.log("✅ Connected!");
    return pool.request().query("SELECT 1 as number");
  })
  .then(result => {
    console.log("Result:", result.recordset);
  })
  .catch(err => {
    console.error("❌ Connection error:", err);
  });