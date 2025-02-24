const swiper = new Swiper('.swiper-container', {
  loop: true,
  pagination: {
    el: '.swiper-pagination',
    clickable: true,
  },
  navigation: {
    nextEl: '.swiper-button-next',
    prevEl: '.swiper-button-prev',
  },
  autoplay: {
    delay: 3000,
    disableOnInteraction: false,
  },
});
function toggleNav() {
  const nav = document.getElementById('verticalNav');
  const hamburger = document.querySelector('.hamburger');
  nav.classList.toggle('show-nav');
  hamburger.classList.toggle('active'); // Toggle the hamburger animation
}
document.getElementById('contactForm').addEventListener('submit', function(event) {
  event.preventDefault(); // Prevent the form from submitting normally

  // Collect form data
  var formData = new FormData(this);

  // Send the form data using AJAX
  var xhr = new XMLHttpRequest();
  xhr.open('POST', 'contact.php', true);
  xhr.onload = function () {
    if (xhr.status === 200) {
      if (xhr.responseText === 'success') {
        // On success, hide form and show success message
        document.querySelector('.contact-form').style.display = 'none';
        document.getElementById('submitMessage').style.display = 'block';
      } else if (xhr.responseText === 'validation_error') {
        alert('Please fill in all the fields.');
      } else {
        alert('There was an error sending your message. Please try again later.');
      }
    } else {
      alert('There was a problem submitting your form. Please try again.');
    }
  };
  xhr.send(formData);
});
document.getElementById('contactForm').addEventListener('submit', function(event) {
  event.preventDefault(); // Prevent actual form submission

  var formData = new FormData(this); // Get form data

  fetch('contact.php', {
      method: 'POST',
      body: formData
  })
  .then(response => response.json()) // Parse the JSON response
  .then(data => {
      if (data.status === 'success') {
          // Show success message
          document.querySelector('.contact-form').style.display = 'none'; // Hide form
          document.getElementById('submitMessage').style.display = 'block'; // Show submit message
          document.getElementById('submitMessage').innerHTML = data.message;
      } else {
          // Show error message
          alert(data.message); // Show error message from PHP
      }
  })
  .catch(error => {
      console.error('Error:', error);
      alert("An error occurred, please try again.");
  });
});

const menuIcon = document.getElementById('menu-icon');
const navLinks = document.getElementById('nav-links');

menuIcon.addEventListener('click', () => {
  navLinks.classList.toggle('active');
});

menuIcon.addEventListener('click', () => {
  navLinks.classList.toggle('active'); // Toggles the 'active' class to show/hide menu
});

