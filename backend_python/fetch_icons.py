import urllib.request
import re
import os

urls = {
    'github': 'https://www.flaticon.com/free-icon/github_733609',
    'instagram': 'https://www.flaticon.com/free-icon/instagram_1384063',
    'linkedin': 'https://www.flaticon.com/free-icon/linkedin_3488338'
}

headers = {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'}

dest_dir = r"c:\flutterdev\project\project_office\assets\images"
os.makedirs(dest_dir, exist_ok=True)

for name, url in urls.items():
    try:
        req = urllib.request.Request(url, headers=headers)
        html = urllib.request.urlopen(req).read().decode('utf-8')
        img_match = re.search(r'https://cdn-icons-png\.flaticon\.com/512/[0-9]+/[0-9]+\.png', html)
        if not img_match:
            img_match = re.search(r'https://cdn-icons-png\.flaticon\.com/[^\s"\']+\.png', html)
            
        if img_match:
            img_url = img_match.group(0)
            print(f"Found {name} PNG: {img_url}")
            img_req = urllib.request.Request(img_url, headers=headers)
            dest_path = os.path.join(dest_dir, f"{name}.png")
            with urllib.request.urlopen(img_req) as response, open(dest_path, 'wb') as out_file:
                out_file.write(response.read())
            print(f"Saved {dest_path}")
        else:
            print(f"No PNG match found for {name}")
    except Exception as e:
        print(f"Error for {name}: {e}")
