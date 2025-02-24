<?php
// Database connection details
$servername = "localhost";
$username = "root";
$password = "";
$dbname = "contact_form";

// Create connection
$conn = new mysqli($servername, $username, $password, $dbname);

// Check connection
if ($conn->connect_error) {
    die("Connection failed: " . $conn->connect_error);
}

// SQL query to select all messages
$sql = "SELECT id, name, email, message, timestamp FROM contact_messages ORDER BY timestamp DESC";
$result = $conn->query($sql);

if ($result->num_rows > 0) {
    // Output data for each row
    while ($row = $result->fetch_assoc()) {
        echo "<div>";
        echo "<h3>" . $row["name"] . " (" . $row["email"] . ")</h3>";
        echo "<p>" . nl2br($row["message"]) . "</p>";
        echo "<p><small>Sent on: " . $row["timestamp"] . "</small></p>";
        echo "</div><hr>";
    }
} else {
    echo "No messages found.";
}

// Close connection
$conn->close();
?>
