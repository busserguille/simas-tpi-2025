-- MySQL/MariaDB schema for: Gestión de Clientes, Administración de Usuarios,
-- ABM de Productos y Registro de Compras/Ventas
-- Compatible con MySQL 8.0+ y MariaDB 10.5+

-- Recomendado ejecutar con un usuario con privilegios adecuados.
-- Opcional: crear base de datos y usarla
-- CREATE DATABASE IF NOT EXISTS tienda CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
-- USE tienda;

SET FOREIGN_KEY_CHECKS = 0;

-- Drop views first
DROP VIEW IF EXISTS invoice_payments_summary;

-- Drop tables (orden inverso a dependencias)
DROP TABLE IF EXISTS inventory_movements;
DROP TABLE IF EXISTS invoice_lines;
DROP TABLE IF EXISTS invoices;
DROP TABLE IF EXISTS payments;
DROP TABLE IF EXISTS sale_lines;
DROP TABLE IF EXISTS sales;
DROP TABLE IF EXISTS purchase_lines;
DROP TABLE IF EXISTS purchases;
DROP TABLE IF EXISTS stock_items;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS suppliers;
DROP TABLE IF EXISTS client_alerts;
DROP TABLE IF EXISTS client_history;
DROP TABLE IF EXISTS clients;
DROP TABLE IF EXISTS user_roles;
DROP TABLE IF EXISTS roles;
DROP TABLE IF EXISTS users;

SET FOREIGN_KEY_CHECKS = 1;

-- ==================================
-- Administración de usuarios
-- ==================================
CREATE TABLE users (
  user_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(100) NOT NULL UNIQUE,
  email VARCHAR(255) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  full_name VARCHAR(200) NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE roles (
  role_id SMALLINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  role_key VARCHAR(50) NOT NULL UNIQUE, -- 'admin','buyer','seller'
  role_name VARCHAR(100) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE user_roles (
  user_id BIGINT NOT NULL,
  role_id SMALLINT NOT NULL,
  assigned_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  assigned_by BIGINT NULL,
  PRIMARY KEY (user_id, role_id),
  CONSTRAINT fk_user_roles_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
  CONSTRAINT fk_user_roles_role FOREIGN KEY (role_id) REFERENCES roles(role_id) ON DELETE RESTRICT,
  CONSTRAINT fk_user_roles_assigned_by FOREIGN KEY (assigned_by) REFERENCES users(user_id) ON DELETE SET NULL
) ENGINE=InnoDB;

INSERT INTO roles (role_key, role_name)
VALUES ('admin','Administrador'),('buyer','Comprador'),('seller','Vendedor')
ON DUPLICATE KEY UPDATE role_name = VALUES(role_name);

-- ==================================
-- Gestión de clientes
-- ==================================
CREATE TABLE clients (
  client_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  document_type VARCHAR(20) NOT NULL,
  document_number VARCHAR(50) NOT NULL,
  name VARCHAR(200) NOT NULL,
  email VARCHAR(255) NULL,
  phone VARCHAR(50) NULL,
  address VARCHAR(500) NULL,
  is_enabled TINYINT(1) NOT NULL DEFAULT 1,
  credit_limit DECIMAL(14,2) NOT NULL DEFAULT 0,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_client_doc (document_type, document_number)
) ENGINE=InnoDB;

CREATE TABLE client_history (
  history_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  client_id BIGINT NOT NULL,
  action_type VARCHAR(50) NOT NULL, -- 'verification','contact','note'
  action_detail TEXT NOT NULL,
  created_by BIGINT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_client_history_client FOREIGN KEY (client_id) REFERENCES clients(client_id) ON DELETE CASCADE,
  CONSTRAINT fk_client_history_user FOREIGN KEY (created_by) REFERENCES users(user_id) ON DELETE SET NULL,
  INDEX idx_client_history_client (client_id)
) ENGINE=InnoDB;

CREATE TABLE client_alerts (
  alert_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  client_id BIGINT NOT NULL,
  alert_type VARCHAR(50) NOT NULL, -- 'late_payment','general'
  alert_message TEXT NOT NULL,
  is_resolved TINYINT(1) NOT NULL DEFAULT 0,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  resolved_at TIMESTAMP NULL DEFAULT NULL,
  CONSTRAINT fk_client_alerts_client FOREIGN KEY (client_id) REFERENCES clients(client_id) ON DELETE CASCADE,
  INDEX idx_client_alerts_client (client_id)
) ENGINE=InnoDB;

-- ==================================
-- Proveedores, productos y stock
-- ==================================
CREATE TABLE suppliers (
  supplier_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(200) NOT NULL,
  email VARCHAR(255) NULL,
  phone VARCHAR(50) NULL,
  address VARCHAR(500) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE products (
  product_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  sku VARCHAR(100) NOT NULL UNIQUE,
  name VARCHAR(200) NOT NULL,
  description TEXT NULL,
  unit_of_measure VARCHAR(50) NOT NULL DEFAULT 'unit',
  cost_price DECIMAL(14,2) NOT NULL DEFAULT 0,
  sale_price DECIMAL(14,2) NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE stock_items (
  product_id BIGINT NOT NULL PRIMARY KEY,
  quantity_on_hand DECIMAL(18,3) NOT NULL DEFAULT 0,
  quantity_reserved DECIMAL(18,3) NOT NULL DEFAULT 0,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_stock_items_product FOREIGN KEY (product_id) REFERENCES products(product_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE inventory_movements (
  movement_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  product_id BIGINT NOT NULL,
  movement_type VARCHAR(50) NOT NULL, -- 'purchase_receipt','sale_issue','adjustment','reservation','release'
  quantity DECIMAL(18,3) NOT NULL,
  reference_type VARCHAR(50) NOT NULL, -- 'purchase','sale','manual','order'
  reference_id BIGINT NULL,
  notes TEXT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  created_by BIGINT NULL,
  CONSTRAINT chk_inventory_qty CHECK (quantity > 0),
  CONSTRAINT fk_inventory_product FOREIGN KEY (product_id) REFERENCES products(product_id) ON DELETE CASCADE,
  CONSTRAINT fk_inventory_user FOREIGN KEY (created_by) REFERENCES users(user_id) ON DELETE SET NULL,
  INDEX idx_inventory_product (product_id),
  INDEX idx_inventory_reference (reference_type, reference_id)
) ENGINE=InnoDB;

-- ==================================
-- Compras
-- ==================================
CREATE TABLE purchases (
  purchase_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  supplier_id BIGINT NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'created', -- 'created','ordered','received','verified','cancelled'
  order_date DATE NOT NULL DEFAULT (CURRENT_DATE),
  received_date DATE NULL,
  verified_date DATE NULL,
  created_by BIGINT NULL,
  notes TEXT NULL,
  CONSTRAINT fk_purchases_supplier FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT,
  CONSTRAINT fk_purchases_user FOREIGN KEY (created_by) REFERENCES users(user_id) ON DELETE SET NULL,
  INDEX idx_purchases_supplier (supplier_id)
) ENGINE=InnoDB;

CREATE TABLE purchase_lines (
  purchase_line_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  purchase_id BIGINT NOT NULL,
  product_id BIGINT NOT NULL,
  quantity_ordered DECIMAL(18,3) NOT NULL,
  quantity_received DECIMAL(18,3) NOT NULL DEFAULT 0,
  unit_cost DECIMAL(14,2) NOT NULL,
  CONSTRAINT chk_purchase_qty_ordered CHECK (quantity_ordered > 0),
  CONSTRAINT chk_purchase_qty_received CHECK (quantity_received >= 0),
  CONSTRAINT fk_purchase_lines_purchase FOREIGN KEY (purchase_id) REFERENCES purchases(purchase_id) ON DELETE CASCADE,
  CONSTRAINT fk_purchase_lines_product FOREIGN KEY (product_id) REFERENCES products(product_id) ON DELETE RESTRICT,
  INDEX idx_purchase_lines_purchase (purchase_id),
  INDEX idx_purchase_lines_product (product_id)
) ENGINE=InnoDB;

-- ==================================
-- Ventas, facturación y pagos
-- ==================================
CREATE TABLE sales (
  sale_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  client_id BIGINT NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'created', -- 'created','confirmed','invoiced','cancelled'
  order_date DATE NOT NULL DEFAULT (CURRENT_DATE),
  confirmed_at TIMESTAMP NULL,
  created_by BIGINT NULL,
  notes TEXT NULL,
  CONSTRAINT fk_sales_client FOREIGN KEY (client_id) REFERENCES clients(client_id) ON DELETE RESTRICT,
  CONSTRAINT fk_sales_user FOREIGN KEY (created_by) REFERENCES users(user_id) ON DELETE SET NULL,
  INDEX idx_sales_client (client_id)
) ENGINE=InnoDB;

CREATE TABLE sale_lines (
  sale_line_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  sale_id BIGINT NOT NULL,
  product_id BIGINT NOT NULL,
  quantity DECIMAL(18,3) NOT NULL,
  unit_price DECIMAL(14,2) NOT NULL,
  CONSTRAINT chk_sale_qty CHECK (quantity > 0),
  CONSTRAINT chk_sale_price CHECK (unit_price >= 0),
  CONSTRAINT fk_sale_lines_sale FOREIGN KEY (sale_id) REFERENCES sales(sale_id) ON DELETE CASCADE,
  CONSTRAINT fk_sale_lines_product FOREIGN KEY (product_id) REFERENCES products(product_id) ON DELETE RESTRICT,
  INDEX idx_sale_lines_sale (sale_id),
  INDEX idx_sale_lines_product (product_id)
) ENGINE=InnoDB;

CREATE TABLE invoices (
  invoice_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  sale_id BIGINT NOT NULL UNIQUE,
  invoice_number VARCHAR(100) NOT NULL UNIQUE,
  invoice_date DATE NOT NULL DEFAULT (CURRENT_DATE),
  total_amount DECIMAL(14,2) NOT NULL,
  CONSTRAINT chk_invoice_total CHECK (total_amount >= 0),
  CONSTRAINT fk_invoices_sale FOREIGN KEY (sale_id) REFERENCES sales(sale_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE invoice_lines (
  invoice_line_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  invoice_id BIGINT NOT NULL,
  product_id BIGINT NOT NULL,
  quantity DECIMAL(18,3) NOT NULL,
  unit_price DECIMAL(14,2) NOT NULL,
  CONSTRAINT chk_invoice_qty CHECK (quantity > 0),
  CONSTRAINT chk_invoice_price CHECK (unit_price >= 0),
  CONSTRAINT fk_invoice_lines_invoice FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id) ON DELETE CASCADE,
  CONSTRAINT fk_invoice_lines_product FOREIGN KEY (product_id) REFERENCES products(product_id) ON DELETE RESTRICT,
  INDEX idx_invoice_lines_invoice (invoice_id)
) ENGINE=InnoDB;

CREATE TABLE payments (
  payment_id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  client_id BIGINT NOT NULL,
  invoice_id BIGINT NULL,
  payment_method VARCHAR(30) NOT NULL, -- 'cash','transfer','card'
  status VARCHAR(20) NOT NULL DEFAULT 'pending', -- 'pending','accepted','rejected'
  amount DECIMAL(14,2) NOT NULL,
  payment_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  notes TEXT NULL,
  CONSTRAINT chk_payment_amount CHECK (amount >= 0),
  CONSTRAINT fk_payments_client FOREIGN KEY (client_id) REFERENCES clients(client_id) ON DELETE RESTRICT,
  CONSTRAINT fk_payments_invoice FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id) ON DELETE SET NULL,
  INDEX idx_payments_client (client_id),
  INDEX idx_payments_invoice (invoice_id)
) ENGINE=InnoDB;

-- ==================================
-- Vista de resumen de pagos por factura
-- ==================================
CREATE OR REPLACE VIEW invoice_payments_summary AS
SELECT i.invoice_id,
       i.total_amount,
       COALESCE(SUM(CASE WHEN p.status = 'accepted' THEN p.amount ELSE 0 END), 0) AS amount_paid,
       i.total_amount - COALESCE(SUM(CASE WHEN p.status = 'accepted' THEN p.amount ELSE 0 END), 0) AS amount_due
FROM invoices i
LEFT JOIN payments p ON p.invoice_id = i.invoice_id
GROUP BY i.invoice_id, i.total_amount;

-- ==================================
-- Procedimientos almacenados (Workflows clave por módulo)
-- ==================================
DELIMITER $$

-- Gestión de clientes
CREATE PROCEDURE sp_client_register(
  IN p_document_type VARCHAR(20),
  IN p_document_number VARCHAR(50),
  IN p_name VARCHAR(200),
  IN p_email VARCHAR(255),
  IN p_phone VARCHAR(50),
  IN p_address VARCHAR(500),
  IN p_credit_limit DECIMAL(14,2)
)
BEGIN
  INSERT INTO clients (document_type, document_number, name, email, phone, address, credit_limit)
  VALUES (p_document_type, p_document_number, p_name, p_email, p_phone, p_address, IFNULL(p_credit_limit, 0));
END $$

CREATE PROCEDURE sp_client_verify(
  IN p_client_id BIGINT,
  IN p_detail TEXT,
  IN p_user_id BIGINT
)
BEGIN
  INSERT INTO client_history (client_id, action_type, action_detail, created_by)
  VALUES (p_client_id, 'verification', IFNULL(p_detail, 'Verificación realizada'), p_user_id);
END $$

CREATE PROCEDURE sp_client_check_enabled(
  IN p_client_id BIGINT
)
BEGIN
  SELECT is_enabled FROM clients WHERE client_id = p_client_id;
END $$

CREATE PROCEDURE sp_client_log_contact(
  IN p_client_id BIGINT,
  IN p_detail TEXT,
  IN p_user_id BIGINT
)
BEGIN
  INSERT INTO client_history (client_id, action_type, action_detail, created_by)
  VALUES (p_client_id, 'contact', p_detail, p_user_id);
END $$

CREATE PROCEDURE sp_client_alert_if_due(
  IN p_client_id BIGINT
)
BEGIN
  DECLARE v_due DECIMAL(14,2);
  SELECT COALESCE(SUM(s.amount_due), 0) INTO v_due
  FROM invoice_payments_summary s
  JOIN invoices i ON i.invoice_id = s.invoice_id
  JOIN sales sa ON sa.sale_id = i.sale_id
  WHERE sa.client_id = p_client_id;

  IF v_due > 0 THEN
    INSERT INTO client_alerts (client_id, alert_type, alert_message)
    VALUES (p_client_id, 'late_payment', CONCAT('Cliente con deuda de $', FORMAT(v_due, 2)));
  END IF;

  SELECT v_due AS total_due;
END $$

-- Administración de usuarios
CREATE PROCEDURE sp_user_register(
  IN p_username VARCHAR(100),
  IN p_email VARCHAR(255),
  IN p_password_hash VARCHAR(255),
  IN p_full_name VARCHAR(200)
)
BEGIN
  INSERT INTO users (username, email, password_hash, full_name)
  VALUES (p_username, p_email, p_password_hash, p_full_name);
  SELECT LAST_INSERT_ID() AS user_id;
END $$

CREATE PROCEDURE sp_user_assign_role(
  IN p_user_id BIGINT,
  IN p_role_key VARCHAR(50),
  IN p_assigned_by BIGINT
)
BEGIN
  DECLARE v_role_id SMALLINT;
  SELECT role_id INTO v_role_id FROM roles WHERE role_key = p_role_key;
  IF v_role_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Role not found';
  END IF;
  INSERT IGNORE INTO user_roles (user_id, role_id, assigned_by)
  VALUES (p_user_id, v_role_id, p_assigned_by);
END $$

-- ABM de productos y compras (stock)
CREATE PROCEDURE sp_product_create(
  IN p_sku VARCHAR(100),
  IN p_name VARCHAR(200),
  IN p_description TEXT,
  IN p_uom VARCHAR(50),
  IN p_cost_price DECIMAL(14,2),
  IN p_sale_price DECIMAL(14,2)
)
BEGIN
  INSERT INTO products (sku, name, description, unit_of_measure, cost_price, sale_price)
  VALUES (p_sku, p_name, p_description, IFNULL(p_uom,'unit'), IFNULL(p_cost_price,0), IFNULL(p_sale_price,0));
  INSERT IGNORE INTO stock_items (product_id) VALUES (LAST_INSERT_ID());
END $$

CREATE PROCEDURE sp_purchase_create(
  IN p_supplier_id BIGINT,
  IN p_created_by BIGINT,
  IN p_notes TEXT
)
BEGIN
  INSERT INTO purchases (supplier_id, status, created_by, notes)
  VALUES (p_supplier_id, 'created', p_created_by, p_notes);
  SELECT LAST_INSERT_ID() AS purchase_id;
END $$

CREATE PROCEDURE sp_purchase_add_line(
  IN p_purchase_id BIGINT,
  IN p_product_id BIGINT,
  IN p_qty DECIMAL(18,3),
  IN p_unit_cost DECIMAL(14,2)
)
BEGIN
  INSERT INTO purchase_lines (purchase_id, product_id, quantity_ordered, unit_cost)
  VALUES (p_purchase_id, p_product_id, p_qty, p_unit_cost);
END $$

CREATE PROCEDURE sp_purchase_receive_line(
  IN p_purchase_line_id BIGINT,
  IN p_qty_received DECIMAL(18,3),
  IN p_user_id BIGINT
)
BEGIN
  DECLARE v_purchase_id BIGINT;
  DECLARE v_product_id BIGINT;
  UPDATE purchase_lines
  SET quantity_received = quantity_received + p_qty_received
  WHERE purchase_line_id = p_purchase_line_id;

  SELECT purchase_id, product_id INTO v_purchase_id, v_product_id
  FROM purchase_lines WHERE purchase_line_id = p_purchase_line_id;

  INSERT INTO inventory_movements (product_id, movement_type, quantity, reference_type, reference_id, created_by)
  VALUES (v_product_id, 'purchase_receipt', p_qty_received, 'purchase', v_purchase_id, p_user_id);

  INSERT INTO stock_items (product_id, quantity_on_hand)
  VALUES (v_product_id, p_qty_received)
  ON DUPLICATE KEY UPDATE quantity_on_hand = quantity_on_hand + VALUES(quantity_on_hand);

  UPDATE purchases
  SET status = 'received', received_date = CURRENT_DATE
  WHERE purchase_id = v_purchase_id AND status IN ('created','ordered');
END $$

CREATE PROCEDURE sp_purchase_verify(
  IN p_purchase_id BIGINT
)
BEGIN
  UPDATE purchases
  SET status = 'verified', verified_date = CURRENT_DATE
  WHERE purchase_id = p_purchase_id AND status = 'received';
END $$

-- Ventas, stock y facturación
CREATE PROCEDURE sp_sale_create(
  IN p_client_id BIGINT,
  IN p_created_by BIGINT,
  IN p_notes TEXT
)
BEGIN
  INSERT INTO sales (client_id, created_by, notes)
  VALUES (p_client_id, p_created_by, p_notes);
  SELECT LAST_INSERT_ID() AS sale_id;
END $$

CREATE PROCEDURE sp_sale_add_line(
  IN p_sale_id BIGINT,
  IN p_product_id BIGINT,
  IN p_qty DECIMAL(18,3),
  IN p_unit_price DECIMAL(14,2)
)
BEGIN
  INSERT INTO sale_lines (sale_id, product_id, quantity, unit_price)
  VALUES (p_sale_id, p_product_id, p_qty, p_unit_price);
END $$

CREATE PROCEDURE sp_sale_check_and_confirm(
  IN p_sale_id BIGINT,
  IN p_user_id BIGINT
)
BEGIN
  DECLARE v_missing INT DEFAULT 0;
  -- Reservar stock si hay disponibilidad; si no, informar ruptura de stock
  START TRANSACTION;
  -- Para cada línea, revisar existencia
  SELECT COUNT(*) INTO v_missing FROM (
    SELECT sl.product_id
    FROM sale_lines sl
    JOIN stock_items si ON si.product_id = sl.product_id
    WHERE sl.sale_id = p_sale_id
      AND (si.quantity_on_hand - si.quantity_reserved) < sl.quantity
  ) AS t;

  IF v_missing > 0 THEN
    ROLLBACK;
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ruptura de stock: no hay disponibilidad suficiente';
  END IF;

  -- Reservar
  UPDATE stock_items si
  JOIN sale_lines sl ON sl.product_id = si.product_id
  SET si.quantity_reserved = si.quantity_reserved + sl.quantity
  WHERE sl.sale_id = p_sale_id;

  -- Registrar movimiento de reserva (opcional por producto)
  INSERT INTO inventory_movements (product_id, movement_type, quantity, reference_type, reference_id, created_by)
  SELECT sl.product_id, 'reservation', sl.quantity, 'sale', p_sale_id, p_user_id
  FROM sale_lines sl WHERE sl.sale_id = p_sale_id;

  UPDATE sales SET status = 'confirmed', confirmed_at = CURRENT_TIMESTAMP WHERE sale_id = p_sale_id;
  COMMIT;
END $$

CREATE PROCEDURE sp_sale_issue_stock(
  IN p_sale_id BIGINT,
  IN p_user_id BIGINT
)
BEGIN
  START TRANSACTION;
  -- Descontar stock y liberar reserva
  UPDATE stock_items si
  JOIN sale_lines sl ON sl.product_id = si.product_id
  SET si.quantity_on_hand = si.quantity_on_hand - sl.quantity,
      si.quantity_reserved = si.quantity_reserved - sl.quantity
  WHERE sl.sale_id = p_sale_id;

  -- Movimiento de salida
  INSERT INTO inventory_movements (product_id, movement_type, quantity, reference_type, reference_id, created_by)
  SELECT sl.product_id, 'sale_issue', sl.quantity, 'sale', p_sale_id, p_user_id
  FROM sale_lines sl WHERE sl.sale_id = p_sale_id;

  COMMIT;
END $$

CREATE PROCEDURE sp_invoice_create_from_sale(
  IN p_sale_id BIGINT,
  IN p_invoice_number VARCHAR(100)
)
BEGIN
  DECLARE v_total DECIMAL(14,2);
  SELECT SUM(sl.quantity * sl.unit_price) INTO v_total FROM sale_lines sl WHERE sl.sale_id = p_sale_id;
  IF v_total IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta no tiene líneas';
  END IF;
  INSERT INTO invoices (sale_id, invoice_number, total_amount)
  VALUES (p_sale_id, p_invoice_number, v_total);
  INSERT INTO invoice_lines (invoice_id, product_id, quantity, unit_price)
  SELECT i.invoice_id, sl.product_id, sl.quantity, sl.unit_price
  FROM sale_lines sl
  JOIN invoices i ON i.sale_id = sl.sale_id
  WHERE sl.sale_id = p_sale_id;
END $$

CREATE PROCEDURE sp_payment_register(
  IN p_client_id BIGINT,
  IN p_invoice_id BIGINT,
  IN p_method VARCHAR(30),
  IN p_amount DECIMAL(14,2),
  IN p_status VARCHAR(20)
)
BEGIN
  INSERT INTO payments (client_id, invoice_id, payment_method, amount, status)
  VALUES (p_client_id, p_invoice_id, p_method, p_amount, COALESCE(p_status,'pending'));
END $$

DELIMITER ;

-- ==================================
-- Triggers
-- ==================================
-- Mantener updated_at ya se maneja con ON UPDATE CURRENT_TIMESTAMP, por lo que no se requieren triggers adicionales para ese fin.

-- Nota: Validaciones avanzadas y restricciones por rol se aplican a nivel de aplicación usando la tabla roles y user_roles.

-- Fin del script MySQL/MariaDB
