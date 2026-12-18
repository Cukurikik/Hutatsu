'use strict';
const { handleLanguages } = require('../_lib/core.cjs');
module.exports = (req, res) => handleLanguages(req, res);
module.exports.config = { maxDuration: 30 };
