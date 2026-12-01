package db;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;

public class DB_CONNECTION {
	// 0. các biến để kết nối tới database
	String url = "jdbc:mysql://localhost:3306/cinema_management?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=Asia/Ho_Chi_Minh";
	String user = "root";
	String password = "@Sigma2006.sql";
	//String password = "root";
	private static DB_CONNECTION instance;

	private Connection connection;

	private DB_CONNECTION() {

	}
	
	public Connection getConnection() {
		return this.connection;
	}

	public static DB_CONNECTION getInstance() {
		if (instance == null) {
			instance = new DB_CONNECTION(); // Chỉ tạo mới 1 lần duy nhất
		}
		return instance;
	}

	public Connection createConnection() {
		try {
			if (connection == null || !connection.isValid(2)) {
				// Mở kết nối và lưu vào biến connection
				this.connection = DriverManager.getConnection(url, user, password);
				System.out.println("Kết nối MySQL thành công!");
			}
		} catch (SQLException ex) {
			System.out.println("Lỗi kết nối: " + ex.getMessage());
		}
		return connection;
	}

	public void closeConnection() {
		if (connection != null) {
			try {
				connection.close();
				System.out.println("Đã đóng kế nối");
			} catch (SQLException ex) {
				ex.printStackTrace();
			}
			connection = null;
			instance = null; // để lần getInstance sau mở lại được
		}
	}
}