import os
from PIL import Image, ImageDraw, ImageFont

dest_dir = r"c:\flutterdev\project\project_office\assets\images"
os.makedirs(dest_dir, exist_ok=True)
size = (512, 512)

# 1. LinkedIn Icon
def create_linkedin():
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    # Rounded rectangle background
    draw.rounded_rectangle([0, 0, 512, 512], radius=110, fill=(10, 102, 194, 255))
    
    # White "in" text
    try:
        font = ImageFont.truetype("arialbd.ttf", 290)
    except:
        font = ImageFont.load_default()
        
    # Draw 'in'
    draw.text((115, 75), "in", font=font, fill=(255, 255, 255, 255))
    img.save(os.path.join(dest_dir, "linkedin.png"))
    print("Created linkedin.png")

# 2. GitHub Icon
def create_github():
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    # Rounded rectangle dark background
    draw.rounded_rectangle([0, 0, 512, 512], radius=110, fill=(24, 23, 23, 255))
    
    # White Circle body
    draw.ellipse([110, 110, 402, 402], fill=(255, 255, 255, 255))
    # Cutout face
    draw.ellipse([160, 240, 352, 370], fill=(24, 23, 23, 255))
    # Ears
    draw.polygon([(160, 160), (210, 100), (230, 170)], fill=(255, 255, 255, 255))
    draw.polygon([(352, 160), (302, 100), (282, 170)], fill=(255, 255, 255, 255))
    
    img.save(os.path.join(dest_dir, "github.png"))
    print("Created github.png")

# 3. Instagram Icon
def create_instagram():
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    
    # Radial/Diagonal Gradient
    for y in range(512):
        for x in range(512):
            r = int(131 + (247 - 131) * (x / 512.0))
            g = int(58 + (119 - 58) * (y / 512.0))
            b = int(180 + (55 - 180) * ((x + y) / 1024.0))
            # Check rounded corner
            img.putpixel((x, y), (r, g, b, 255))
            
    # Apply rounded mask
    mask = Image.new("L", size, 0)
    mask_draw = ImageDraw.Draw(mask)
    mask_draw.rounded_rectangle([0, 0, 512, 512], radius=110, fill=255)
    img.putalpha(mask)
    
    draw = ImageDraw.Draw(img)
    # White camera outline
    draw.rounded_rectangle([110, 110, 402, 402], radius=75, outline=(255, 255, 255, 255), width=32)
    # Lens circle
    draw.ellipse([196, 196, 316, 316], outline=(255, 255, 255, 255), width=32)
    # Flash dot
    draw.ellipse([335, 155, 365, 185], fill=(255, 255, 255, 255))
    
    img.save(os.path.join(dest_dir, "instagram.png"))
    print("Created instagram.png")

create_linkedin()
create_github()
create_instagram()
