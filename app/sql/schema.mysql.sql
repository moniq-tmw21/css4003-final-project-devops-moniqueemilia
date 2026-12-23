CREATE DATABASE IF NOT EXISTS campus;
USE campus;
CREATE TABLE IF NOT EXISTS items (
  id INT PRIMARY KEY AUTO_INCREMENT,
  title VARCHAR(200) NOT NULL,
  description TEXT NOT NULL,
  created_at DATETIME NOT NULL,
  attachment_key VARCHAR(300),
  attachment_name VARCHAR(200),
  attachment_type VARCHAR(100)
);
