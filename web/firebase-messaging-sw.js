importScripts('https://www.gstatic.com/firebasejs/13.1.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.1.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyBkod--3oAbXOS3hS2rTzqfPAlnpsNAVCQ',
  appId: '1:39388253362:web:71c09eaf0500895de7cdab',
  messagingSenderId: '39388253362',
  projectId: 'compass-database-480ea',
  authDomain: 'compass-database-480ea.firebaseapp.com',
  storageBucket: 'compass-database-480ea.firebasestorage.app',
});
firebase.messaging();
