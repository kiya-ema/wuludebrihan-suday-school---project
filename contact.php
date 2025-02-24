<?php
// Enable error reporting
error_reporting(E_ALL);
ini_set('display_errors', 1);

// Set the response header to JSON
header('Content-Type: application/json');

// Database connection
$servername = "localhost";
$username = "root";       
$password = "";          
$dbname = "contact_form";  

// Create connection
$conn = new mysqli($servername, $username, $password, $dbname);

// Test database connection
if ($conn->connect_error) {
    die(json_encode(array('status' => 'error', 'message' => "Connection failed: " . $conn->connect_error)));
} 

// Check if the form is submitted
if ($_SERVER["REQUEST_METHOD"] == "POST") {
    // Get the form values
    $name = htmlspecialchars($_POST['name']);
    $email = htmlspecialchars($_POST['email']);
    $message = htmlspecialchars($_POST['message']);

    // Simple validation
    if (!empty($name) && !empty($email) && !empty($message)) {
        // Prepare SQL statement
        $stmt = $conn->prepare("INSERT INTO messages (name, email, message) VALUES (?, ?, ?)");
        $stmt->bind_param("sss", $name, $email, $message);

        // Execute the statement
        if ($stmt->execute()) {
            echo json_encode(array('status' => 'success', 'message' => "እናመሰግናለን , $name! መልዕክቶትን ስላስቀመጡልን."));
        } else {
            echo json_encode(array('status' => 'error', 'message' => "Error: " . $stmt->error));
        }
        $stmt->close();
    } else {
        echo json_encode(array('status' => 'error', 'message' => "Please fill in all fields."));
    }
} else {
    echo json_encode(array('status' => 'error', 'message' => "Invalid request method."));
}

// Close connection
$conn->close();
?>
