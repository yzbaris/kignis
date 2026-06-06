#version 330 core
in vec3 fragPosition;
in vec2 fragTexCoord;
in vec3 fragNormal;
in vec4 fragColor;

uniform sampler2D texture0;
uniform vec4 colDiffuse;

// Our custom lighting variables!
uniform vec3 sunDirection;
uniform vec3 sunColor;
uniform float ambientStrength;

out vec4 finalColor;

void main()
{
    // Get the color from your Krita texture
    vec4 texelColor = texture(texture0, fragTexCoord);
    
    // 1. Ambient Light (The base brightness of the world so shadows aren't pitch black)
    vec3 ambient = ambientStrength * sunColor;
    
    // 2. Diffuse Light (The direct sunlight)
    vec3 norm = normalize(fragNormal);
    vec3 lightDir = normalize(-sunDirection); 
    
    // If the surface points away from the sun, diff becomes 0.0 (shadow)
    float diff = max(dot(norm, lightDir), 0.0);
    vec3 diffuse = diff * sunColor;
    
    // Combine them together
    vec3 lighting = ambient + diffuse;
    
    // Output the final pixel
    finalColor = texelColor * vec4(lighting, 1.0) * colDiffuse;
}
