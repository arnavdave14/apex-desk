const express = require('express');
const multer = require('multer');
const cors = require('cors');
const path = require('path');
const fs = require('fs');

const app = express();
const PORT = 3000;

// Middleware
app.use(cors());
app.use(express.json()); // To parse JSON bodies
app.use('/uploads', express.static(path.join(__dirname, 'uploads'))); // Serve uploads statically

// Configure Multer for local storage
const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    const uploadDir = path.join(__dirname, 'uploads');
    if (!fs.existsSync(uploadDir)) {
      fs.mkdirSync(uploadDir);
    }
    cb(null, uploadDir);
  },
  filename: (req, file, cb) => {
    // Save with original name or a timestamp to avoid conflicts
    const uniqueSuffix = Date.now() + '-' + Math.round(Math.random() * 1E9);
    cb(null, 'logo-' + uniqueSuffix + path.extname(file.originalname));
  }
});

const upload = multer({ storage: storage });

// Temporary in-memory database representation
let mockDatabaseSettings = {};

// POST Endpoint for saving settings and logo
app.post('/api/settings', upload.single('companyLogo'), (req, res) => {
  try {
    const textData = req.body;
    let logoUrl = textData.companyLogoUrl || ""; // fallback to existing URL

    // If a new file was uploaded, generate the new URL
    if (req.file) {
      // Create absolute URL or relative URL based on your needs
      logoUrl = `http://localhost:${PORT}/uploads/${req.file.filename}`;
    }

    // Combine into final settings object
    const finalSettings = {
      ...textData,
      companyLogoUrl: logoUrl,
      updatedAt: new Date().toISOString()
    };

    // Simulate saving to Database
    mockDatabaseSettings = finalSettings;

    console.log("Settings successfully saved:", finalSettings);

    // Return the saved data to the client
    return res.status(200).json({
      message: "Settings saved successfully",
      settings: finalSettings
    });

  } catch (error) {
    console.error("Error saving settings:", error);
    return res.status(500).json({ error: "Internal Server Error" });
  }
});

// GET Endpoint to fetch settings
app.get('/api/settings', (req, res) => {
  return res.status(200).json(mockDatabaseSettings);
});

app.listen(PORT, () => {
  console.log(`Server is running on http://localhost:${PORT}`);
});
